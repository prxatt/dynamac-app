import SwiftUI

/// Integrates the orb's motion over time so a change of state glides instead of jumping:
/// speed and the work, attention and unread levels all ease toward their targets.
final class OrbClock {
    struct Levels { var work = 0.0, attention = 0.0, unread = 0.0, phase = 0.0, spin = 0.0 }
    private var last: Date?
    private var speed = 0.8
    private(set) var levels = Levels()

    func advance(to date: Date, working: Bool, attention: Bool, unread: Bool, animated: Bool) -> Levels {
        guard let last else {
            // The first reading is the starting state, not a transition.
            self.last = date
            levels.work = working ? 1 : 0; levels.attention = attention ? 1 : 0; levels.unread = unread ? 1 : 0
            speed = working ? 2.4 : 0.8
            return levels
        }
        let dt = min(0.25, max(0, date.timeIntervalSince(last)))
        self.last = date
        func ease(_ value: inout Double, to target: Double, over seconds: Double) { value += (target - value) * (1 - exp(-dt / seconds)) }
        ease(&levels.work, to: working ? 1 : 0, over: 0.45)
        ease(&levels.attention, to: attention ? 1 : 0, over: 0.35)
        ease(&levels.unread, to: unread ? 1 : 0, over: 0.5)
        ease(&speed, to: working ? 2.4 : 0.8, over: 0.8)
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

    /// Small orbs (the closed notch) draw less often than the large ones.
    private var frameInterval: TimeInterval {
        let small = size < 24
        if isActive || fastFrames { return small ? 1.0 / 20.0 : 1.0 / 30.0 }
        return small ? 1.0 / 12.0 : 1.0 / 20.0
    }

    /// "Done" is green for every agent, so a finished result reads the same everywhere.
    static let doneGreen = Color(red: 0.26, green: 0.86, blue: 0.5)

    var body: some View {
        // One steady clock whenever the orb is on screen, so state changes can ease in and out.
        TimelineView(.animation(minimumInterval: frameInterval, paused: animationTime != nil || !visible || reduceMotion)) { timeline in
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
            let sphereEdge = size * 0.83
            let brightness = exhausted ? 0.32 : min(1.15, 0.86 + 0.18 * lv.work + 0.1 * max(lv.unread, lv.attention))
            Circle().fill(.black)
                .frame(width: sphereEdge, height: sphereEdge)
                .colorEffect(ShaderLibrary.agentOrb(
                    .float2(sphereEdge, sphereEdge), .float(t), .float(lv.work), .float(lv.attention), .float(lv.unread),
                    .float(brightness), .color(accent), .color(Self.doneGreen)))
                .frame(width: size, height: size)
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
