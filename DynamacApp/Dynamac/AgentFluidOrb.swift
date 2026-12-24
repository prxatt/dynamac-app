import SwiftUI

/// Integrates the orb's motion over time so a change of state glides instead of jumping:
/// speed and the work, attention and unread levels all ease toward their targets.
final class OrbClock {
    struct Levels { var work = 0.0, attention = 0.0, unread = 0.0, phase = 0.0, spin = 0.0 }
    private var last: Date?
    private var speed = 0.35
    private(set) var levels = Levels()

    func advance(to date: Date, working: Bool, attention: Bool, unread: Bool, animated: Bool) -> Levels {
        guard let last else {
            // The first reading is the starting state, not a transition.
            self.last = date
            levels.work = working ? 1 : 0; levels.attention = attention ? 1 : 0; levels.unread = unread ? 1 : 0
            speed = working ? 2.4 : 0.35
            return levels
        }
        let dt = min(0.25, max(0, date.timeIntervalSince(last)))
        self.last = date
        func ease(_ value: inout Double, to target: Double, over seconds: Double) { value += (target - value) * (1 - exp(-dt / seconds)) }
        ease(&levels.work, to: working ? 1 : 0, over: 0.45)
        ease(&levels.attention, to: attention ? 1 : 0, over: 0.35)
        ease(&levels.unread, to: unread ? 1 : 0, over: 0.5)
        ease(&speed, to: working ? 2.4 : 0.35, over: 0.8)
        if animated {
            levels.phase += dt * speed
            levels.spin += dt * (30 + 190 * levels.work)
        }
        return levels
    }
}

/// Glass currents express activity; the outer rim measures real account allowance.
struct AgentFluidOrb: View {
    let color: Color
    let working: Bool
    let unread: Bool
    let attention: Bool
    let size: CGFloat
    var accountUsage: CodexAccountUsagePayload? = nil
    /// Illustrations share their scene clock; live agent buttons keep the default independent clock.
    var animationTime: Double? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var clock = OrbClock()
    /// Full frame rate while the orb is doing something or easing between states; a calm trickle otherwise.
    @State private var fastFrames = false

    private var isActive: Bool { working || attention || unread }

    var body: some View {
        // One steady clock whenever the orb is on screen, so state changes can ease in and out.
        TimelineView(.animation(minimumInterval: (isActive || fastFrames) ? 1 / 24 : 1 / 8, paused: animationTime != nil || !visible || reduceMotion)) { timeline in
            let lv: OrbClock.Levels = {
                if let animationTime { return .init(work: working ? 1 : 0, attention: attention ? 1 : 0, unread: unread ? 1 : 0, phase: animationTime, spin: animationTime * 90) }
                if reduceMotion { return .init(work: working ? 1 : 0, attention: attention ? 1 : 0, unread: unread ? 1 : 0, phase: 0, spin: 0) }
                return clock.advance(to: timeline.date, working: working, attention: attention, unread: unread, animated: true)
            }()
            let remaining = accountUsage?.fiveHourRemainingFraction()
            let exhausted = accountUsage?.hasReachedLimit() == true
            let accent = exhausted ? Color.orange : color
            let t = lv.phase
            let breath = (1 - cos(t * 2 * .pi / 6)) / 2
            Canvas { context, canvas in
                let edge = min(canvas.width, canvas.height)
                let inset = edge * 0.085
                let sphere = CGRect(x: inset, y: inset, width: edge - inset * 2, height: edge - inset * 2)
                let brightness = exhausted ? 0.32 : min(1, 0.8 + 0.2 * lv.work + 0.12 * max(lv.unread, lv.attention))
                context.clip(to: Path(ellipseIn: sphere))
                context.fill(Path(ellipseIn: sphere), with: .linearGradient(
                    Gradient(colors: [.black.opacity(0.92), accent.opacity(brightness * 0.55), .black.opacity(0.96)]),
                    startPoint: CGPoint(x: edge * 0.2, y: 0), endPoint: CGPoint(x: edge * 0.8, y: edge)))

                // A six-second breath carries two broad currents through the glass.
                // Their movement and contrast remain visible even at a 28-point diameter.
                for index in 0..<2 {
                    let phase = Double(index) * .pi
                    let center = CGPoint(x: edge * (0.5 + 0.25 * sin(t * 0.34 + phase)),
                                         y: edge * (0.5 + 0.22 * cos(t * 0.28 + phase)))
                    context.fill(Path(ellipseIn: sphere), with: .radialGradient(
                        Gradient(colors: [accent.opacity(brightness * (0.7 + 0.25 * breath)), .clear]),
                        center: center, startRadius: edge * 0.025, endRadius: edge * 0.48))
                    var ribbon = Path()
                    ribbon.move(to: CGPoint(x: -edge * 0.15, y: edge * (index == 0 ? 0.72 : 0.3)))
                    ribbon.addCurve(to: CGPoint(x: edge * 1.15, y: edge * (index == 0 ? 0.28 : 0.8)),
                                    control1: CGPoint(x: edge * 0.22, y: edge * (0.15 + 0.24 * sin(t * 0.4 + phase))),
                                    control2: CGPoint(x: edge * 0.74, y: edge * (0.85 + 0.22 * cos(t * 0.32 + phase))))
                    // The soft bloom needs a blur pass; at small sizes it is invisible and costs the most.
                    if edge >= 40 {
                        var bloom = context
                        bloom.addFilter(.blur(radius: edge * 0.07))
                        bloom.stroke(ribbon, with: .color(accent.opacity(brightness * 0.9)),
                                     style: StrokeStyle(lineWidth: edge * 0.23, lineCap: .round))
                    }
                    context.stroke(ribbon, with: .linearGradient(
                        Gradient(colors: [.clear, accent.opacity(brightness), .white.opacity(brightness * (0.48 + 0.22 * breath)), .clear]),
                        startPoint: CGPoint(x: 0, y: edge), endPoint: CGPoint(x: edge, y: 0)),
                        style: StrokeStyle(lineWidth: edge * (0.075 + 0.025 * breath), lineCap: .round))
                }
                // Depth: darkened limb, warm bounce light low-right, thin bright fresnel edge.
                context.fill(Path(ellipseIn: sphere), with: .radialGradient(
                    Gradient(colors: [.clear, .clear, .black.opacity(0.55)]),
                    center: CGPoint(x: edge * 0.42, y: edge * 0.40), startRadius: edge * 0.05, endRadius: edge * 0.56))
                context.fill(Path(ellipseIn: sphere), with: .radialGradient(
                    Gradient(colors: [accent.opacity(brightness * 0.55), .clear]),
                    center: CGPoint(x: edge * 0.72, y: edge * 0.84), startRadius: 0, endRadius: edge * 0.34))
                context.stroke(Path(ellipseIn: sphere.insetBy(dx: edge * 0.012, dy: edge * 0.012)), with: .linearGradient(
                    Gradient(colors: [.white.opacity(0.0), accent.opacity(brightness * 0.9), .white.opacity(brightness * 0.55)]),
                    startPoint: CGPoint(x: edge * 0.2, y: edge * 0.1), endPoint: CGPoint(x: edge * 0.85, y: edge)),
                    lineWidth: edge * 0.045)
                // Crisp reflected light reads as glass rather than a flat colored bead.
                let highlight = CGPoint(x: edge * (0.29 + 0.07 * sin(t * 0.4)), y: edge * (0.25 + 0.04 * breath))
                context.fill(Path(ellipseIn: sphere), with: .radialGradient(
                    Gradient(colors: [.white.opacity(brightness * 0.9), .white.opacity(brightness * 0.16), .clear]),
                    center: highlight, startRadius: 0, endRadius: edge * 0.22))
                let glint = CGRect(x: highlight.x - edge * 0.055, y: highlight.y - edge * 0.025,
                                   width: edge * 0.11, height: edge * 0.05)
                context.fill(Path(ellipseIn: glint), with: .color(.white.opacity(brightness * 0.85)))
            }
            .scaleEffect(1 + (0.02 - 0.0) * lv.work * (2 * breath - 1))
            .background {
                // Halos fade with the state: idle orbs keep a faint glow, working orbs a strong breathing one.
                if !exhausted {
                    Circle().fill(accent.opacity((0.16 + 0.06 * breath) * (1 - lv.work) + (0.38 + 0.22 * breath) * lv.work))
                        .padding(size * (0.14 - 0.02 * lv.work)).blur(radius: size * (0.14 + 0.03 * lv.work))
                        .scaleEffect(1 + 0.12 * lv.work)
                }
            }
            .overlay {
                // A bright arc circles the orb while the agent works. It is always present and fades with `work`.
                Circle().trim(from: 0, to: 0.3)
                    .stroke(AngularGradient(colors: [accent.opacity(0), .white.opacity(0.95)], center: .center, startAngle: .zero, endAngle: .degrees(108)),
                            style: StrokeStyle(lineWidth: max(1.6, size * 0.07), lineCap: .round))
                    .rotationEffect(.degrees(lv.spin))
                    .padding(size * 0.03)
                    .opacity(lv.work)
                // A waiting agent breathes a gold ring.
                let pulse = (1 + sin(lv.phase * 1.7)) / 2
                Circle().stroke(Color(red: 1, green: 0.87, blue: 0.44).opacity((0.35 + 0.6 * pulse) * lv.attention), lineWidth: max(1.4, size * 0.06))
                    .scaleEffect(1.02 + 0.08 * pulse * lv.attention).padding(size * 0.03)
                Circle().inset(by: size * 0.085).strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.7), accent.opacity(0.5), .white.opacity(0.1)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.7)
                if let remaining {
                    Circle().inset(by: 1).strokeBorder(.white.opacity(0.12), lineWidth: 1.5)
                    Circle().trim(from: 0, to: exhausted ? 1 : remaining)
                        .stroke(accent.opacity(exhausted ? 1 : 0.8), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                        .rotationEffect(.degrees(-90)).padding(1)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: remaining)
                } else if exhausted {
                    Circle().inset(by: 1).strokeBorder(accent, lineWidth: 1.6)
                }
                // A finished result keeps a living rim: a tinted ring and a bright arc that slowly glides.
                ZStack {
                    Circle().inset(by: size * 0.085).strokeBorder(accent.opacity(0.7), lineWidth: 1.1)
                    Circle().trim(from: 0.5, to: 0.95)
                        .stroke(accent.opacity(0.9), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .padding(size * 0.085).blur(radius: 1.6)
                    Circle().trim(from: 0.5, to: 0.95)
                        .stroke(.white, style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
                        .padding(size * 0.085)
                }
                .rotationEffect(.degrees(sin(lv.spin * .pi / 180 * 0.12) * 14))
                .opacity(lv.unread * (0.82 + 0.18 * breath))
                Circle().fill(exhausted ? Color.orange : .white)
                    .frame(width: 5, height: 5)
                    .shadow(color: (exhausted ? Color.orange : accent).opacity(0.9), radius: 2.5)
                    .offset(x: size * 0.33, y: -size * 0.33)
                    .opacity(exhausted ? 1 : lv.attention)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.3), radius: 2, y: 2)
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .onChange(of: isActive) { _, _ in
            fastFrames = true
            Task {
                try? await Task.sleep(for: .seconds(1.6))
                fastFrames = false
            }
        }
        .accessibilityHidden(true)
    }
}
