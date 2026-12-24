#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// Five styles of slow, meditative light, all drawn in OKLab so blends stay clean and colorful instead of going
// muddy in the middle. One style runs per pixel, chosen per song. Highlights are tone-mapped, not darkened.

// MARK: Helpers

static float auraHash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static float2 auraGradient(float2 p) {
    float a = auraHash(p) * 6.2831853;
    return float2(cos(a), sin(a));
}

// Gradient noise with a quintic fade: no blotchy cell edges.
static float auraNoise(float2 p) {
    float2 i = floor(p), f = fract(p);
    float2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    float a = dot(auraGradient(i), f);
    float b = dot(auraGradient(i + float2(1, 0)), f - float2(1, 0));
    float c = dot(auraGradient(i + float2(0, 1)), f - float2(0, 1));
    float d = dot(auraGradient(i + float2(1, 1)), f - float2(1, 1));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y) * 0.5 + 0.5;
}

static float auraFbm(float2 p) { return auraNoise(p) * 0.65 + auraNoise(p * 2.03 + 7.1) * 0.35; }

static float3 oklabToSrgb(float3 lab) {
    float l_ = lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z;
    float m_ = lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z;
    float s_ = lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z;
    float l = l_ * l_ * l_, m = m_ * m_ * m_, s = s_ * s_ * s_;
    float3 lin = float3(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s);
    lin = max(lin, 0.0);
    return select(12.92 * lin, 1.055 * pow(lin, 1.0 / 2.4) - 0.055, lin > 0.0031308);
}

// How far a color sits outside what the display can show (0 when it fits).
static float gamutExcess(float3 lab) {
    float l_ = lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z;
    float m_ = lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z;
    float s_ = lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z;
    float l = l_ * l_ * l_, m = m_ * m_ * m_, s = s_ * s_ * s_;
    float3 lin = float3(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s);
    return max(0.0, max(max(lin.x, max(lin.y, lin.z)) - 1.0, -min(lin.x, min(lin.y, lin.z))));
}

// Smooth walk through the five stops (OKLab), darkest at 0 to lightest at 1. A Catmull-Rom spline, so the
// slope is continuous at every stop: no flat plateaus, and so no contour lines where a plateau ends.
static float3 palette(thread const float3 *cs, float t) {
    float x = clamp(t, 0.0, 1.0) * 4.0;
    int i = min(3, int(floor(x)));
    float f = x - float(i);
    float3 p0 = cs[max(i - 1, 0)], p1 = cs[i], p2 = cs[i + 1], p3 = cs[min(i + 2, 4)];
    float3 v = 0.5 * ((2.0 * p1) + (p2 - p0) * f + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * f * f + (3.0 * p1 - p0 - 3.0 * p2 + p3) * f * f * f);
    return float3(clamp(v.x, 0.02, 1.0), v.yz);
}

// Soft, glossy lighting for a height field: wrapped diffuse for depth, a broad specular sheen, a faint rim.
// It moves lightness and leaves the colors alone, so the surface reads as liquid and three-dimensional,
// without outlines.
static float3 lightSurface(float3 lab, float2 grad, float2 uv, float aspect, float t, float strength, float energy, float3 highlight) {
    float3 n = normalize(float3(-grad * strength, 1.0));
    float2 lp = float2(0.5 + 0.34 * sin(t * 0.23), 0.5 + 0.28 * cos(t * 0.19));
    float3 L = normalize(float3((lp - uv) * float2(aspect, 1.0), 0.62));
    float diffuse = clamp(dot(n, L) * 0.5 + 0.5, 0.0, 1.0);
    float3 H = normalize(L + float3(0.0, 0.0, 1.0));
    float spec = pow(max(dot(n, H), 0.0), 36.0);
    float rim = pow(1.0 - n.z, 2.6);
    lab.x *= 0.72 + 0.46 * diffuse;
    lab.x += spec * 0.20 * energy + rim * 0.06;
    lab.yz = mix(lab.yz, highlight.yz, clamp(spec * 0.30, 0.0, 0.4));
    return lab;
}

static float2 rot(float2 p, float a) { return float2(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a)); }

// MARK: Styles. Each returns an OKLab color for uv (0...1, aspect-corrected centered coords in `c`).

// 0. Mesh: five soft pools of color on slow Lissajous paths, blended like a mesh gradient.
static float3 styleMesh(thread const float3 *cs, float2 c, float t, float density, float angle, float s1, float s2) {
    float2 q = rot(c, angle * 0.4);
    q += 0.05 * float2(sin(q.y * 3.1 * density + t * 0.5), cos(q.x * 2.7 * density - t * 0.43));
    float3 acc = 0.0; float wsum = 0.0;
    for (int i = 0; i < 5; i++) {
        float fi = float(i);
        float2 pos = float2(0.56 * sin(t * (0.27 + 0.07 * fi) + fi * 1.9 + s1 * 6.0),
                            0.36 * cos(t * (0.23 + 0.06 * fi) + fi * 2.3 + s2 * 6.0));
        float d = length(q - pos);
        // Tighter pools than a plain average, so each color holds its own patch and the movement reads.
        float w = exp(-d * d * (6.0 + 2.0 * density));
        acc += cs[i] * w; wsum += w;
    }
    return acc / max(wsum, 1e-4);
}

// 1. Silk: gradient-noise cloth, lit by a wandering light; lighting moves lightness and keeps the colors.
static float silkFold(float2 p, float t) {
    float2 q = float2(auraNoise(p + float2(0.0, t * 0.30)), auraNoise(p + float2(5.2, 1.3) - t * 0.22));
    float v = auraNoise(p + 2.2 * q + float2(t * 0.16, 0.0));
    return v * 0.84 + auraNoise(p * 1.7 + 2.6 * q) * 0.16;
}
static float3 styleSilk(thread const float3 *cs, float2 c, float2 uv, float aspect, float t, float density, float strength, float angle, float energy) {
    float2 p = rot(c, angle + 0.06 * sin(t * 0.21)) * (density * (1.0 + 0.05 * sin(t * 0.17))) + 3.0;
    float h = silkFold(p, t);
    float e = 0.05;
    float2 grad = float2(silkFold(p + float2(e, 0), t) - silkFold(p - float2(e, 0), t),
                         silkFold(p + float2(0, e), t) - silkFold(p - float2(0, e), t)) / (2.0 * e);
    float hc = h + 0.055 * sin(t * 0.37 + p.x * 0.6) + 0.035 * sin(t * 0.23 - p.y * 0.8);
    float3 lab = palette(cs, hc * 1.18 - 0.1);
    lab = lightSurface(lab, grad * 0.5, uv, aspect, t, strength * 0.7, energy, cs[4]);
    float ridge = 1.0 - abs(auraNoise(p * 2.1 + float2(t * 0.12, -t * 0.09)) * 2.0 - 1.0);
    float vein = pow(smoothstep(0.84, 1.0, ridge), 3.0) * smoothstep(0.30, 0.65, h);
    lab.x += vein * 0.10 * energy;
    return lab;
}

// 2. Caustics: the web of light on a pool floor, tinted by the cover. Slow, and soft at the edges.
static float3 styleCaustics(thread const float3 *cs, float2 c, float t, float density, float angle, float energy) {
    // The classic formulation lives far from the origin (about -250), where the terms stay well scaled.
    float2 p = rot(c, angle) * (4.2 * density) - 250.0;
    float2 i = p;
    float v = 1.0;
    const float inten = 0.0055;
    for (int n = 0; n < 5; n++) {
        float tt = t * 0.5 * (1.0 - 3.5 / float(n + 1));
        i = p + float2(cos(tt - i.x) + sin(tt + i.y), sin(tt - i.y) + cos(tt + i.x));
        v += 1.0 / length(float2(p.x / (sin(i.x + tt) / inten), p.y / (cos(i.y + tt) / inten)));
    }
    v /= 5.0;
    v = 1.17 - pow(max(v, 0.0), 1.4);
    float web = pow(clamp(abs(v), 0.0, 1.0), 8.0);
    float depth = 0.5 + 0.5 * auraNoise(c * 1.6 + t * 0.04);
    float3 lab = palette(cs, 0.10 + 0.55 * depth);
    float3 glow = palette(cs, 0.95);
    lab = mix(lab, glow, clamp(web * 0.85 * energy, 0.0, 0.8));
    lab.x += web * 0.08 * energy;
    return lab;
}

// 3. Marble: slow liquid, double-warped noise used as a height field, lit like glossy paint.
static float marbleHeight(float2 p, float t) {
    float2 q = float2(auraFbm(p + t * 0.04), auraFbm(p + float2(5.2, 1.3) - t * 0.03));
    float2 r = float2(auraFbm(p + 1.9 * q + float2(1.7, 9.2) + t * 0.05), auraFbm(p + 1.9 * q + float2(8.3, 2.8) - t * 0.04));
    return auraFbm(p + 1.8 * r);
}
static float3 styleMarble(thread const float3 *cs, float2 c, float2 uv, float aspect, float t, float density, float angle, float strength, float energy) {
    float2 p = rot(c, angle) * (0.75 * density) + 2.0;
    float v = marbleHeight(p, t);
    // Wide differences: the surface normal is smooth, so there are no thin ridges or outlines.
    float e = 0.07;
    float2 grad = float2(marbleHeight(p + float2(e, 0), t) - marbleHeight(p - float2(e, 0), t),
                         marbleHeight(p + float2(0, e), t) - marbleHeight(p - float2(0, e), t)) / (2.0 * e);
    float3 lab = palette(cs, v * 1.25 - 0.12);
    return lightSurface(lab, grad * 0.35, uv, aspect, t, strength * 0.55, energy, cs[4]);
}

// 4. Waves: layered swells with depth. Each layer has its own soft shadow cast on the one behind, a gradient from
// bright crest to deep base, and a thin rim of light along its edge, so the layers read as stacked, rounded forms.
static float3 styleWaves(thread const float3 *cs, float2 c, float2 uv, float t, float density, float angle, float s1, float s2, float energy) {
    float2 q = rot(c, angle * 0.25) + 0.5;
    float3 lab = mix(cs[4], cs[3], clamp(q.y * 1.3, 0.0, 1.0));
    lab.x *= 0.90 + 0.14 * (1.0 - q.y);
    for (int i = 0; i < 5; i++) {
        float fi = float(i);
        float base = 0.18 + 0.17 * fi;
        float y = base + 0.07 * sin(q.x * (2.4 + fi * 0.7) * density + t * (0.20 + 0.04 * fi) + fi * 2.1 + s1 * 6.0)
                       + 0.035 * sin(q.x * (5.3 + fi) * density - t * (0.13 + 0.03 * fi) + s2 * 6.0 + fi);
        float edge = 0.012 + 0.010 * fi;
        float mask = smoothstep(y - edge, y + edge, q.y);
        // The shadow this layer throws on whatever lies behind it, soft and widening toward the viewer.
        float shadowWidth = 0.05 + 0.03 * fi;
        float shadow = smoothstep(y - shadowWidth, y, q.y) * (1.0 - mask);
        lab.x *= 1.0 - 0.30 * shadow;
        float3 layer = cs[min(4, 3 - i + (i > 3 ? 1 : 0))];
        // From a bright crest down to a deeper base.
        float below = clamp((q.y - y) / (0.30 + 0.05 * fi), 0.0, 1.0);
        layer.x *= 1.08 - 0.34 * below;
        // A thin, bright rim along the crest.
        float rim = exp(-pow((q.y - y) / (0.010 + 0.006 * fi), 2.0)) * 0.20 * energy;
        layer.x += rim;
        lab = mix(lab, layer, mask);
    }
    return lab;
}

// MARK: Entry

[[ stitchable ]] half4 silkAura(float2 position, half4 current, float4 bounds, float time,
                                float3 c1, float3 c2, float3 c3, float3 c4, float3 c5,
                                float style, float density, float strength, float grain, float angle, float energy,
                                float s1, float s2, float texture) {
    float2 size = bounds.zw;
    float2 uv = position / size;
    float aspect = size.x / max(size.y, 1.0);
    float2 c = (uv - 0.5) * float2(aspect, 1.0);
    // A slow, wide drift under every style, so even the calmest never looks still.
    c += 0.05 * float2(sin(time * 0.31 + s1 * 6.0), cos(time * 0.27 + s2 * 6.0));
    float3 cs[5] = { c1, c2, c3, c4, c5 };

    float3 lab;
    int st = int(style + 0.5);
    if (st == 0) lab = styleMesh(cs, c, time, density, angle, s1, s2);
    else if (st == 1) lab = styleSilk(cs, c, uv, aspect, time, density, strength, angle, energy);
    else if (st == 2) lab = styleCaustics(cs, c, time, density, angle, energy);
    else if (st == 3) lab = styleMarble(cs, c, uv, aspect, time, density, angle, strength, energy);
    else lab = styleWaves(cs, c, uv, time, density, angle, s1, s2, energy);

    // Slow breath: the whole sheet lifts and settles, and a soft vignette keeps the middle calm.
    float breath = 0.5 + 0.5 * sin(time * 0.9);
    lab.x *= 0.97 + 0.05 * energy * breath;
    float vignette = smoothstep(1.2, 0.3, length(c * float2(0.72, 1.0)));
    lab.x *= 0.86 + 0.14 * vignette;

    // Tone map instead of darkening: lightness is eased below a ceiling so white text holds, colors stay vivid.
    float ceiling = 0.80;
    lab.x = ceiling * tanh(lab.x / ceiling);
    lab.x = max(lab.x, 0.05);
    // Colors the display cannot show lose chroma smoothly, in proportion to how far out they are. A hard
    // yes-or-no here would draw visible contour lines wherever a gradient crosses the edge.
    lab.yz /= 1.0 + 2.5 * gamutExcess(lab);
    lab.yz /= 1.0 + 2.5 * gamutExcess(lab);
    float3 rgb = oklabToSrgb(lab);

    // Texture: fine film grain, and for some songs a faint linen weave.
    float g = auraHash(position + fract(time) * 37.0) - 0.5;
    rgb += g * grain;
    float weave = (sin(position.x * 1.7) * sin(position.y * 1.7)) * 0.012 * texture;
    rgb += weave;
    return half4(half3(clamp(rgb, 0.0, 1.0)), 1.0h);
}
