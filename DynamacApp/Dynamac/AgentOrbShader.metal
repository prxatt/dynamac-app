#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// The agent orb: a small glass sphere with liquid light moving through it. It borrows the full-screen
// aura's recipe (domain-warped gradient noise, a smooth palette, tone-mapped highlights) at a size that
// costs almost nothing per pixel. SwiftUI runs it as a color effect over a black circle.

static float orbHash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static float orbNoise(float2 p) {
    float2 i = floor(p), f = fract(p);
    float2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    return mix(mix(orbHash(i), orbHash(i + float2(1, 0)), u.x),
               mix(orbHash(i + float2(0, 1)), orbHash(i + float2(1, 1)), u.x), u.y);
}

static float orbFbm(float2 p) { return orbNoise(p) * 0.6 + orbNoise(p * 2.07 + 5.3) * 0.4; }

// Arguments: view size in points, seconds on the orb's own clock, then how much it is working, waiting for
// you and holding an unseen result (each 0 to 1), an overall brightness, the agent's colour and the
// colour of "done".
[[ stitchable ]] half4 agentOrb(float2 position, half4 current, float2 size, float time,
                                float work, float attention, float unread, float bright,
                                half4 brand, half4 done) {
    float2 uv = (position / size) * 2.0 - 1.0;
    float r = length(uv);
    float px = 2.0 / min(size.x, size.y);
    float mask = 1.0 - smoothstep(1.0 - px * 1.5, 1.0, r);
    if (mask <= 0.0) return half4(0.0);

    float z = sqrt(max(0.0, 1.0 - r * r));
    float3 n = float3(uv, z);

    // Finished results pull the colour toward green; everything else stays the agent's own.
    float3 tint = mix(float3(brand.rgb), float3(done.rgb), clamp(unread, 0.0, 1.0));
    float3 deep = tint * 0.16;

    // Liquid: two warps of noise carried by a slow swirl. Work makes it flow faster and sharper.
    float speed = 0.55 + 0.9 * work;
    float a = time * 0.18;
    float2 q = float2(cos(a) * uv.x - sin(a) * uv.y, sin(a) * uv.x + cos(a) * uv.y);
    // Sample on the sphere surface so the motion bends around the edge.
    float2 s = q * (0.8 + 0.4 * z);
    float w1 = orbFbm(s * 1.7 + float2(time * 0.21 * speed, -time * 0.17 * speed));
    float w2 = orbFbm(s * 2.3 + w1 * 1.9 - float2(time * 0.13 * speed, time * 0.19 * speed));
    float flow = orbFbm(s * 1.5 + w2 * 2.0 + time * 0.07);

    // Body colour: dark glass lit from within by the flow, with a bright ridge where currents meet.
    float body = smoothstep(0.25, 0.85, flow);
    float ridge = pow(1.0 - abs(2.0 * flow - 1.0), 3.0);
    float3 col = mix(deep, tint, body * (0.75 + 0.2 * work));
    col += tint * ridge * (0.35 + 0.25 * work);
    col += float3(1.0) * pow(ridge, 3.0) * (0.22 + 0.2 * work);

    // Light: soft from the upper left, a darkened limb, a rim of the agent's colour, a crisp highlight.
    float3 L = normalize(float3(-0.45, -0.55, 0.7));
    float diffuse = clamp(dot(n, L), 0.0, 1.0);
    col *= 0.55 + 0.6 * diffuse;
    float rim = pow(1.0 - z, 2.4);
    col += tint * rim * 0.9;
    col += float3(1.0) * pow(1.0 - z, 5.0) * 0.28;
    float3 H = normalize(L + float3(0, 0, 1));
    float spec = pow(clamp(dot(n, H), 0.0, 1.0), 38.0);
    col += float3(1.0) * spec * 0.85;
    // A faint bounce low on the right keeps the underside from going flat.
    col += tint * pow(clamp(dot(n, normalize(float3(0.6, 0.7, 0.4))), 0.0, 1.0), 3.0) * 0.18;

    // Waiting for you: a slow warm swell. A result ready: a soft green bloom.
    col += float3(1.0, 0.82, 0.4) * attention * (0.10 + 0.08 * sin(time * 2.6)) * (0.3 + z);
    col += float3(done.rgb) * unread * 0.12 * (0.5 + 0.5 * sin(time * 1.4));

    // Tone-map the highlights instead of clipping them, then apply overall brightness.
    col = col / (1.0 + 0.22 * col);
    col *= bright;
    return half4(half3(col * mask), half(mask));
}
