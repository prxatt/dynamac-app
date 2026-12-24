import SwiftUI

/// A small drawn weather scene. It moves only when asked to, and never under Reduce Motion.
struct WeatherGlyph: View {
    let condition: WeatherCondition
    var isDay = true
    var size: CGFloat = 28
    var animated = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let sun = Color(red: 255 / 255, green: 223 / 255, blue: 112 / 255)
    private static let sunEdge = Color(red: 255 / 255, green: 150 / 255, blue: 60 / 255)
    private static let moon = Color(red: 246 / 255, green: 244 / 255, blue: 228 / 255)
    private static let drop = Color(red: 150 / 255, green: 200 / 255, blue: 255 / 255)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: !animated || reduceMotion)) { clock in
            let t = animated && !reduceMotion ? clock.date.timeIntervalSinceReferenceDate : 0
            Canvas { context, canvas in
                let e = min(canvas.width, canvas.height)
                draw(&context, e: e, t: t)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func draw(_ context: inout GraphicsContext, e: CGFloat, t: Double) {
        let sway = CGFloat(sin(t * 0.8)) * e * 0.02
        switch condition {
        case .clear:
            body(&context, e: e, t: t, center: CGPoint(x: e / 2, y: e / 2), scale: 1)
        case .partlyCloudy:
            body(&context, e: e, t: t, center: CGPoint(x: e * 0.36, y: e * 0.36), scale: 0.78)
            cloud(&context, e: e, center: CGPoint(x: e * 0.58 + sway, y: e * 0.6), scale: 0.82, shade: 0.0)
        case .cloudy:
            cloud(&context, e: e, center: CGPoint(x: e * 0.4 - sway, y: e * 0.42), scale: 0.66, shade: 0.28)
            cloud(&context, e: e, center: CGPoint(x: e * 0.58 + sway, y: e * 0.6), scale: 0.84, shade: 0.0)
        case .fog:
            for i in 0..<3 {
                let y = e * (0.34 + 0.16 * CGFloat(i))
                let x = e * 0.18 + CGFloat(sin(t * 0.7 + Double(i))) * e * 0.05
                let bar = CGRect(x: x, y: y, width: e * (i == 1 ? 0.6 : 0.5), height: e * 0.075)
                context.fill(Path(roundedRect: bar, cornerRadius: e * 0.04), with: .color(.white.opacity(0.85 - 0.12 * Double(i))))
            }
        case .drizzle, .rain:
            cloud(&context, e: e, center: CGPoint(x: e * 0.5, y: e * 0.4), scale: 0.86, shade: 0.12)
            let count = condition == .rain ? 4 : 3
            for i in 0..<count {
                let phase = (t * (condition == .rain ? 1.3 : 0.8) + Double(i) * 0.27).truncatingRemainder(dividingBy: 1)
                let x = e * (0.3 + 0.14 * CGFloat(i))
                let y = e * 0.58 + CGFloat(phase) * e * 0.3
                var drop = Path(); drop.move(to: CGPoint(x: x, y: y)); drop.addLine(to: CGPoint(x: x - e * 0.03, y: y + e * 0.08))
                context.stroke(drop, with: .color(Self.drop.opacity(1 - phase * 0.8)), style: StrokeStyle(lineWidth: max(1.2, e * 0.05), lineCap: .round))
            }
        case .snow:
            cloud(&context, e: e, center: CGPoint(x: e * 0.5, y: e * 0.4), scale: 0.86, shade: 0.12)
            for i in 0..<5 {
                let phase = (t * 0.45 + Double(i) * 0.21).truncatingRemainder(dividingBy: 1)
                let x = e * (0.26 + 0.12 * CGFloat(i)) + CGFloat(sin(t * 1.4 + Double(i))) * e * 0.025
                let y = e * 0.6 + CGFloat(phase) * e * 0.3
                context.fill(Path(ellipseIn: CGRect(x: x - e * 0.025, y: y, width: e * 0.05, height: e * 0.05)), with: .color(.white.opacity(1 - phase * 0.7)))
            }
        case .thunder:
            let cycle = t.truncatingRemainder(dividingBy: 3.2)
            let flash = cycle < 0.14 ? 1.0 : 0.0
            cloud(&context, e: e, center: CGPoint(x: e * 0.5, y: e * 0.38), scale: 0.88, shade: 0.4 - 0.25 * flash)
            var bolt = Path()
            bolt.move(to: CGPoint(x: e * 0.54, y: e * 0.52)); bolt.addLine(to: CGPoint(x: e * 0.42, y: e * 0.72))
            bolt.addLine(to: CGPoint(x: e * 0.5, y: e * 0.72)); bolt.addLine(to: CGPoint(x: e * 0.44, y: e * 0.92))
            bolt.addLine(to: CGPoint(x: e * 0.64, y: e * 0.66)); bolt.addLine(to: CGPoint(x: e * 0.55, y: e * 0.66)); bolt.closeSubpath()
            context.fill(bolt, with: .color(Self.sun.opacity(0.75 + 0.25 * flash)))
        }
    }

    /// Sun by day, moon and stars by night.
    private func body(_ context: inout GraphicsContext, e: CGFloat, t: Double, center: CGPoint, scale: CGFloat) {
        let r = e * 0.2 * scale
        if isDay {
            let pulse = 0.85 + 0.15 * sin(t * 1.6)
            context.fill(Path(ellipseIn: CGRect(x: center.x - r * 1.9, y: center.y - r * 1.9, width: r * 3.8, height: r * 3.8)),
                         with: .radialGradient(Gradient(colors: [Self.sun.opacity(0.45 * pulse), .clear]), center: center, startRadius: r * 0.5, endRadius: r * 1.9))
            for i in 0..<8 {
                let angle = Double(i) * .pi / 4 + t * 0.35
                var ray = Path()
                ray.move(to: CGPoint(x: center.x + CGFloat(cos(angle)) * r * 1.35, y: center.y + CGFloat(sin(angle)) * r * 1.35))
                ray.addLine(to: CGPoint(x: center.x + CGFloat(cos(angle)) * r * 1.75, y: center.y + CGFloat(sin(angle)) * r * 1.75))
                context.stroke(ray, with: .color(Self.sun.opacity(0.9)), style: StrokeStyle(lineWidth: max(1.3, e * 0.045), lineCap: .round))
            }
            context.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                         with: .radialGradient(Gradient(colors: [Self.sun, Self.sunEdge]), center: CGPoint(x: center.x - r * 0.3, y: center.y - r * 0.3), startRadius: 0, endRadius: r * 1.3))
        } else {
            context.drawLayer { layer in
                layer.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)), with: .color(Self.moon))
                layer.blendMode = .destinationOut
                layer.fill(Path(ellipseIn: CGRect(x: center.x - r * 0.25, y: center.y - r * 1.1, width: r * 1.9, height: r * 1.9)), with: .color(.black))
            }
            for (index, spot) in [(0.74, 0.26), (0.84, 0.5), (0.66, 0.1)].enumerated() {
                let twinkle = 0.5 + 0.5 * sin(t * 2 + Double(index) * 2)
                let p = CGPoint(x: e * spot.0, y: e * spot.1)
                context.fill(Path(ellipseIn: CGRect(x: p.x - e * 0.025, y: p.y - e * 0.025, width: e * 0.05, height: e * 0.05)), with: .color(.white.opacity(0.4 + 0.6 * twinkle)))
            }
        }
    }

    private func cloud(_ context: inout GraphicsContext, e: CGFloat, center c: CGPoint, scale s: CGFloat, shade: Double) {
        func shape(_ dy: CGFloat) -> Path {
            var path = Path()
            for (dx, cy, rr) in [(-0.16, 0.03, 0.13), (0.0, -0.05, 0.17), (0.17, 0.04, 0.12)] as [(CGFloat, CGFloat, CGFloat)] {
                path.addEllipse(in: CGRect(x: c.x + dx * e * s - rr * e * s, y: c.y + (cy + dy) * e * s - rr * e * s, width: rr * 2 * e * s, height: rr * 2 * e * s))
            }
            path.addRoundedRect(in: CGRect(x: c.x - 0.29 * e * s, y: c.y + (0.0 + dy) * e * s, width: 0.58 * e * s, height: 0.17 * e * s),
                                cornerSize: CGSize(width: 0.085 * e * s, height: 0.085 * e * s))
            return path
        }
        context.fill(shape(0.03), with: .color(Color(white: 0.55, opacity: 0.45)))
        context.fill(shape(0), with: .color(Color(white: 1 - shade, opacity: 0.97)))
    }
}
