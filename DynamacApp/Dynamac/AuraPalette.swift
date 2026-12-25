import AppKit
import SwiftUI

/// A small deterministic generator, so one song always gets the same look and no two songs share it.
struct AuraRandom {
    private var state: UInt64

    init(seed: String) {
        // FNV-1a over the text; Swift's own hashing changes every launch.
        var hash: UInt64 = 14695981039346656037
        for byte in seed.utf8 { hash = (hash ^ UInt64(byte)) &* 1099511628211 }
        state = hash == 0 ? 0x9E3779B97F4A7C15 : hash
    }

    /// splitmix64 step mapped to 0...1.
    mutating func next() -> Double {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z ^= z >> 31
        return Double(z >> 11) / Double(1 << 53)
    }

    mutating func next(in range: ClosedRange<Double>) -> Double { range.lowerBound + (range.upperBound - range.lowerBound) * next() }
}

/// The five looks the light can take. One is chosen per song, from how the cover feels and how long the song is.
enum AuraStyle: Int, CaseIterable {
    case mesh, silk, caustics, marble, waves
}

/// A color in OKLab: lightness and two opponent axes. Blending here stays clean where plain RGB turns muddy.
struct OKLab: Equatable {
    var l: Float, a: Float, b: Float

    init(l: Float, a: Float, b: Float) { self.l = l; self.a = a; self.b = b }

    init(_ color: NSColor) {
        let c = color.usingColorSpace(.sRGB) ?? color
        func lin(_ v: CGFloat) -> Float { let x = Float(v); return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        let r = lin(c.redComponent), g = lin(c.greenComponent), bl = lin(c.blueComponent)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * bl)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * bl)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * bl)
        self.init(l: 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                  a: 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                  b: 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }

    var chroma: Float { (a * a + b * b).squareRoot() }
    var hue: Float { atan2(b, a) }

    static func make(l: Float, chroma: Float, hue: Float) -> OKLab { OKLab(l: l, a: chroma * cos(hue), b: chroma * sin(hue)) }

    static func mix(_ x: OKLab, _ y: OKLab, _ t: Float) -> OKLab {
        OKLab(l: x.l + (y.l - x.l) * t, a: x.a + (y.a - x.a) * t, b: x.b + (y.b - x.b) * t)
    }
}

/// Everything about the light that can vary from song to song: which of five styles, its direction, scale, pace,
/// where in the flow it starts, five colors drawn from the cover (widened in range, never swapped for a fixed
/// set) and a touch of texture. Continuous seeds, so the variety does not run out.
struct AuraLook: Equatable {
    var stops: [OKLab]
    var style: AuraStyle
    var angle: Double
    var density: Double
    var strength: Double
    var speed: Double
    var phase: Double
    var energy: Double
    var s1: Double
    var s2: Double
    var texture: Double

    /// Pace has no audio analysis behind it. It comes from the song's length (short songs move a little quicker,
    /// long ones slower) and from the song's own seed, so it varies without listening to anything.
    static func make(palette: [NSColor], seed: String, duration: TimeInterval = 0) -> AuraLook {
        var random = AuraRandom(seed: seed)
        let stops = Self.stops(from: palette, random: &random)
        let meanChroma = Double(stops.map(\.chroma).reduce(0, +)) / Double(stops.count)
        let meanLight = Double(stops.map(\.l).reduce(0, +)) / Double(stops.count)

        // Smart choice: bright, colorful covers suit pools of color and caustics; dark or quiet covers suit
        // silk and marble; long songs lean toward the slow swells of waves.
        var weights: [AuraStyle: Double] = [
            .mesh: 1.0 + meanChroma * 3,
            .silk: 0.9 + (meanLight < 0.5 ? 0.5 : 0),
            .caustics: meanChroma > 0.08 && meanLight > 0.45 ? 1.0 : 0.25,
            .marble: meanLight < 0.5 ? 1.1 : 0.55,
            .waves: 0.7 + (duration > 240 ? 0.6 : 0),
        ]
        let total = weights.values.reduce(0, +)
        var pick = random.next() * total
        var style = AuraStyle.mesh
        for candidate in AuraStyle.allCases {
            pick -= weights[candidate] ?? 0
            if pick <= 0 { style = candidate; break }
        }
        weights.removeAll()

        let lengthFactor = duration > 30 ? min(1.3, max(0.75, 200 / duration)) : 1.0
        let speedRange: ClosedRange<Double> = switch style {
        case .mesh, .waves: 0.26...0.42
        case .marble: 0.22...0.36
        case .silk: 0.20...0.36
        case .caustics: 0.28...0.44
        }
        let densityRange: ClosedRange<Double> = switch style {
        case .mesh: 0.8...1.5
        case .waves: 0.8...1.4
        case .caustics: 0.8...1.3
        case .marble: 0.8...1.5
        case .silk: 1.0...2.1
        }
        return AuraLook(
            stops: stops,
            style: style,
            angle: random.next(in: 0.0...Double.pi * 2),
            density: random.next(in: densityRange),
            strength: random.next(in: 3.0...5.5),
            speed: random.next(in: speedRange) * lengthFactor,
            phase: random.next(in: 0...80),
            energy: min(1.15, max(0.6, 0.55 + 1.6 * meanChroma)),
            s1: random.next(), s2: random.next(),
            texture: random.next() > 0.65 ? 1 : 0)
    }

    /// Five OKLab stops from the cover's own colors: widened in lightness, a little more chroma, and when the
    /// cover is nearly one hue, neighbouring hues are added so the gradient has somewhere to travel. Gray covers
    /// stay gray.
    private static func stops(from palette: [NSColor], random: inout AuraRandom) -> [OKLab] {
        var labs = palette.map { OKLab($0) }.sorted { $0.l < $1.l }
        if labs.isEmpty { labs = [OKLab(l: 0.2, a: 0, b: 0), OKLab(l: 0.35, a: 0, b: 0), OKLab(l: 0.5, a: 0, b: 0), OKLab(l: 0.65, a: 0, b: 0), OKLab(l: 0.8, a: 0, b: 0)] }
        // Exactly five, by blending neighbours when the cover gave fewer.
        while labs.count < 5 {
            var widest = 0, gap: Float = -1
            for i in 0..<(labs.count - 1) { let d = abs(labs[i + 1].l - labs[i].l); if d > gap { gap = d; widest = i } }
            if labs.count == 1 { labs.append(labs[0]); continue }
            labs.insert(OKLab.mix(labs[widest], labs[widest + 1], 0.5), at: widest + 1)
        }
        labs = Array(labs.prefix(5))

        let meanChroma = labs.map(\.chroma).reduce(0, +) / 5
        // Grayscale covers get the widest range, deep blacks to bright whites, so they have real light and shade.
        let grayscale = meanChroma < 0.03
        for i in labs.indices {
            // A wide lightness range, so even a quiet cover has light and shade for the cloth to move through.
            let target: Float = grayscale ? 0.08 + 0.84 * Float(i) / 4 : 0.20 + 0.66 * Float(i) / 4
            labs[i].l = labs[i].l * (grayscale ? 0.15 : 0.30) + target * (grayscale ? 0.85 : 0.70)
            if labs[i].chroma > 0.006 {
                // Muted covers (beige, warm gray) get a stronger lift so their tint reads; vivid ones a gentle one.
                let gain: Float = labs[i].chroma < 0.06 ? 2.4 : 1.18
                let boosted = min(0.32, max(labs[i].chroma < 0.06 ? 0.03 : 0, labs[i].chroma * gain + 0.01))
                labs[i] = .make(l: labs[i].l, chroma: boosted, hue: labs[i].hue)
            }
        }
        // Nearly one hue: let the gradient travel through neighbouring hues.
        let colorful = labs.filter { $0.chroma > 0.05 }
        if meanChroma > 0.04, let first = colorful.first {
            let spread = colorful.map { abs(atan2(sin($0.hue - first.hue), cos($0.hue - first.hue))) }.max() ?? 0
            if spread < 0.9 {
                let turn = Float(random.next(in: 0.35...0.7))
                labs[1] = .make(l: labs[1].l, chroma: max(labs[1].chroma, 0.08), hue: labs[1].hue + turn)
                labs[3] = .make(l: labs[3].l, chroma: max(labs[3].chroma, 0.08), hue: labs[3].hue - turn * 0.8)
                if random.next() > 0.85 { labs[4] = .make(l: labs[4].l, chroma: max(labs[4].chroma * 0.8, 0.07), hue: labs[4].hue + .pi) }
            }
        }
        return labs
    }
}
