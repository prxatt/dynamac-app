//
//  ClosedMeetingViews.swift
//  Pieces the collapsed notch draws for meetings and charging: a progress ring, a title that
//  scrolls when it is too long, and the battery glyph from the website.
//

import SwiftUI

/// How far through the meeting we are, as a thin green ring.
struct MeetingProgressRing: View {
    let progress: Double
    var size: CGFloat = 16

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.18), lineWidth: 2.6)
            Circle()
                .trim(from: 0, to: max(0.04, progress))
                .stroke(DynamacPalette.live, style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: DynamacPalette.live.opacity(0.6), radius: 2.5)
        }
        .frame(width: size, height: size)
        .animation(.smooth(duration: 0.6), value: progress)
        .accessibilityHidden(true)
    }
}

/// One line that fits, or scrolls a few times and then rests at its start with a soft fade at the edge.
/// It stops moving so a long meeting title does not keep the notch redrawing for the whole hour.
struct NotchMarquee: View {
    let text: String
    var size: CGFloat = 11
    var weight: Font.Weight = .semibold
    var color: Color = .white
    var alignment: Alignment = .trailing

    @State private var textWidth: CGFloat = 0
    @State private var startedAt = Date()
    @State private var finished = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let gap: CGFloat = 28
    private static let speed: CGFloat = 26
    private static let pause: Double = 1.4
    private static let passes = 3

    var body: some View {
        GeometryReader { proxy in
            let overflow = textWidth > proxy.size.width + 0.5
            let cycle = Self.pause + Double((textWidth + Self.gap) / Self.speed)
            Group {
                if overflow && !reduceMotion && !finished {
                    TimelineView(.animation(minimumInterval: 1 / 30)) { clock in
                        let t = clock.date.timeIntervalSince(startedAt).truncatingRemainder(dividingBy: cycle)
                        let shift = t < Self.pause ? 0 : CGFloat(t - Self.pause) * Self.speed
                        HStack(spacing: Self.gap) { label; label }
                            .offset(x: -shift)
                            .frame(width: proxy.size.width, alignment: .leading)
                            // The left edge only softens once the text has moved; at rest the first letter is untouched.
                            .mask(fade(leading: shift > 0.5, trailing: true))
                    }
                    .task(id: text) {
                        try? await Task.sleep(for: .seconds(cycle * Double(Self.passes)))
                        finished = true
                    }
                } else {
                    label.frame(width: proxy.size.width, alignment: overflow ? .leading : alignment)
                        .mask(fade(leading: false, trailing: overflow))
                }
            }
        }
        .frame(height: size + 4)
        .background(label.fixedSize().hidden().onGeometryChange(for: CGFloat.self) { $0.size.width } action: { textWidth = $0 })
        .clipped()
        .onChange(of: text) { _, _ in startedAt = Date(); finished = false }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    private var label: some View {
        Text(text).font(.system(size: size, weight: weight)).foregroundStyle(color).lineLimit(1).fixedSize()
    }

    private func fade(leading: Bool, trailing: Bool) -> some View {
        LinearGradient(stops: [
            .init(color: leading ? .clear : .black, location: 0), .init(color: .black, location: leading ? 0.08 : 0),
            .init(color: .black, location: trailing ? 0.88 : 1), .init(color: trailing ? .clear : .black, location: 1),
        ], startPoint: .leading, endPoint: .trailing)
    }
}

/// The battery glyph from the website: a soft outline, a fill that follows the charge, a nub, and a bolt with a
/// green glow while charging. Drawn on a 26 × 13 grid like the site's SVG.
struct NotchBatteryGlyph: View {
    let level: Float
    let isCharging: Bool
    let isPluggedIn: Bool
    let isLowPower: Bool
    var width: CGFloat = 28

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathe = false

    private var fillColor: Color {
        if isLowPower { return DynamacPalette.sunshine }
        if isCharging || isPluggedIn { return DynamacPalette.live }
        if level <= 20 { return Color(red: 1, green: 0.36, blue: 0.32) }
        return .white
    }

    var body: some View {
        let scale = width / 26
        let fraction = CGFloat(min(max(level, 0), 100) / 100)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 3.6 * scale, style: .continuous)
                .strokeBorder(.white.opacity(0.45), lineWidth: 1.2 * scale)
                .frame(width: 21.5 * scale, height: 11.5 * scale)
                .offset(x: 0.75 * scale, y: 0.75 * scale)
            RoundedRectangle(cornerRadius: 2 * scale, style: .continuous)
                .fill(fillColor)
                .frame(width: max(1.5, 17.8 * fraction) * scale, height: 7.8 * scale)
                .offset(x: 2.6 * scale, y: 2.6 * scale)
                .opacity(isCharging && !reduceMotion ? (breathe ? 1 : 0.78) : 1)
            Capsule()
                .fill(.white.opacity(0.45))
                .frame(width: 1.8 * scale, height: 4.6 * scale)
                .offset(x: 23.2 * scale, y: 4.2 * scale)
            if isCharging {
                BoltShape()
                    .fill(.white)
                    .overlay(BoltShape().stroke(Color(white: 0.03), lineWidth: 0.5 * scale))
                    .frame(width: 26 * scale, height: 13 * scale)
            }
        }
        .frame(width: 26 * scale, height: 13 * scale, alignment: .topLeading)
        .shadow(color: isCharging && !reduceMotion ? DynamacPalette.live.opacity(0.55) : .clear, radius: 4)
        .onAppear { if isCharging && !reduceMotion { withAnimation(.easeInOut(duration: 1.2).repeatForever()) { breathe = true } } }
        .animation(.smooth(duration: 0.3), value: level)
        .accessibilityHidden(true)
    }

    /// The site's bolt path, m12.6 2.4 -4.2 5 h3 l-.8 3.2 4.4-5.2 h-3 z, on the 26 × 13 grid.
    private struct BoltShape: Shape {
        func path(in rect: CGRect) -> Path {
            let sx = rect.width / 26, sy = rect.height / 13
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * sx, y: y * sy) }
            var path = Path()
            path.move(to: p(12.6, 2.4))
            path.addLine(to: p(8.4, 7.4))
            path.addLine(to: p(11.4, 7.4))
            path.addLine(to: p(10.6, 10.6))
            path.addLine(to: p(15.0, 5.4))
            path.addLine(to: p(12.0, 5.4))
            path.closeSubpath()
            return path
        }
    }
}

/// The plug the website shows on the left while charging.
struct NotchPlugGlyph: View {
    var body: some View {
        Image(systemName: "powerplug.portrait")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(DynamacPalette.live)
            .accessibilityHidden(true)
    }
}
