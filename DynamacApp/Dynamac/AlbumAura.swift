import AppKit
import SwiftUI

/// The record's colors, alive: a slow silk of light behind Now Playing, drawn by a Metal shader with fine grain.
/// Each song gets its own direction, density, pace and five-color palette. When the song changes the old
/// silk dissolves into the new one instead of jumping.
struct AlbumAura: View {
    /// The cover's own colors, darkest to lightest.
    let palette: [NSColor]
    /// Title, artist and so on: the same text always gives the same look.
    var seed = ""
    var duration: TimeInterval = 0
    var playing = true
    var animated = true
    /// How much black sits over the silk: more behind small text, less when the silk is the whole picture.
    var scrim: Double = 0.14
    /// 1 draws the prismatic fringe too; 0 skips it (used when the silk covers the whole screen).
    var detail: Double = 1
    /// 1 is the song's own pace; the full-screen takeover runs the silk a little livelier.
    var pace: Double = 1
    /// Added to the look's energy: brighter veins and a deeper breath.
    var energyBoost: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Layer: Identifiable {
        let id = UUID()
        let look: AuraLook
    }

    @State private var layers: [Layer] = []
    @State private var pending: Task<Void, Never>?
    @State private var pruning: Task<Void, Never>?

    private var key: String {
        seed + "\u{1F}" + String(Int(duration)) + "\u{1F}" + palette.map { color in
            let c = color.usingColorSpace(.deviceRGB) ?? color
            return "\(Int(c.redComponent * 15))\(Int(c.greenComponent * 15))\(Int(c.blueComponent * 15))"
        }.joined(separator: ",")
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: detail == 0 ? 1 / 24 : 1 / 20, paused: !animated || reduceMotion || !playing)) { clock in
            let moving = animated && !reduceMotion
            let seconds = moving ? clock.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600) : 0
            ZStack {
                ForEach(layers) { layer in
                    silk(layer.look, seconds: seconds)
                        .transition(.opacity)
                }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 1.8), value: layers.map(\.id))
        .onAppear { if layers.isEmpty { layers = [Layer(look: AuraLook.make(palette: palette, seed: seed, duration: duration))] } }
        .onChange(of: key) { _, _ in
            // A new song changes the title first and the cover colors a moment later; wait for both so there is one dissolve, not two.
            pending?.cancel()
            pending = Task {
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled else { return }
                swapIn()
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func swapIn() {
        let next = Layer(look: AuraLook.make(palette: palette, seed: seed, duration: duration))
        layers.append(next)
        // Layers older than the newest are dropped once the dissolve has finished, so two shaders run only briefly.
        // Skipping songs quickly starts several dissolves; only the latest cleanup may run, and it only removes
        // what is older than its own layer, so the picture can never end up empty.
        let keep = next.id
        pruning?.cancel()
        pruning = Task {
            try? await Task.sleep(for: .seconds(2.0))
            guard !Task.isCancelled else { return }
            if let index = layers.firstIndex(where: { $0.id == keep }), index > 0 {
                layers.removeSubrange(0..<index)
            }
        }
    }

    private func silk(_ look: AuraLook, seconds: Double) -> some View {
        let c = look.stops
        return Rectangle()
            .fill(.black)
            .colorEffect(ShaderLibrary.silkAura(
                .boundingRect, .float(look.phase + seconds * look.speed * pace),
                .float3(c[0].l, c[0].a, c[0].b), .float3(c[1].l, c[1].a, c[1].b), .float3(c[2].l, c[2].a, c[2].b),
                .float3(c[3].l, c[3].a, c[3].b), .float3(c[4].l, c[4].a, c[4].b),
                .float(Double(look.style.rawValue)), .float(look.density), .float(look.strength), .float(0.035),
                .float(look.angle), .float(min(1.5, look.energy + energyBoost)),
                .float(look.s1), .float(look.s2), .float(look.texture)))
            // A light veil only: tone mapping in the shader keeps highlights under control, so the colors stay vivid.
            .overlay(Color.black.opacity(scrim))
    }
}
