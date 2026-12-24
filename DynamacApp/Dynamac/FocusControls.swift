//
//  FocusControls.swift
//  Focus timer for the collapsed notch: a progress ring on the left wing, the
//  remaining time on the right. Display only — the clock lives in IntentPlanBoard.
//

import SwiftUI

enum ClosedFocusStyle {
    /// Both wings share one width so the physical notch stays centered.
    static let wingWidth = ClosedWingMetrics.wingWidth
    static let breakColor = Color(red: 150 / 255, green: 232 / 255, blue: 190 / 255)
}

/// Pure presentation choices for the collapsed focus wings.
struct ClosedFocusPresentation: Equatable {
    var progress: Double
    var timeText: String
    var caption: String?
    var isBreak: Bool
    var isFinished: Bool
    var isFinalMinute: Bool

    @MainActor
    static func make(board: IntentPlanBoard) -> ClosedFocusPresentation? {
        if let cue = board.focusCue, cue.kind == .finished, board.focusPhase == .idle {
            return .init(progress: 1, timeText: "Done", caption: "\(cue.minutes) min", isBreak: false, isFinished: true, isFinalMinute: false)
        }
        switch board.focusPhase {
        case .idle: return nil
        case .work:
            return .init(progress: board.progress,
                         timeText: FocusCountdown.displayTime(seconds: board.secondsLeft),
                         caption: board.focusCue?.kind == .focusResumed ? "Focus" : nil,
                         isBreak: false, isFinished: false, isFinalMinute: board.secondsLeft <= 60)
        case .break:
            return .init(progress: board.breakProgress,
                         timeText: FocusCountdown.displayTime(seconds: board.breakSecondsLeft),
                         caption: "Break", isBreak: true, isFinished: false, isFinalMinute: false)
        }
    }
}

/// Leading dot, soft bloom and a calm breath make progress readable at 24 pt.
struct ClosedFocusRing: View {
    let presentation: ClosedFocusPresentation
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var burst = false

    private var tint: Color { presentation.isBreak ? ClosedFocusStyle.breakColor : DynamacPalette.sunshine }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: reduceMotion || presentation.isFinished)) { clock in
            let t = reduceMotion ? 0 : clock.date.timeIntervalSinceReferenceDate
            let breath = (1 - cos(t * 2 * .pi / (presentation.isFinalMinute ? 1.6 : 5))) / 2
            let line = max(2.2, size * 0.12)
            let progress = min(1, max(0.012, presentation.progress))
            ZStack {
                Circle().fill(tint.opacity(0.10 + 0.10 * breath)).blur(radius: size * 0.16).scaleEffect(1.15)
                Circle().stroke(.white.opacity(0.16), lineWidth: line)
                Circle().trim(from: 0, to: progress)
                    .stroke(AngularGradient(colors: [tint.opacity(0.55), tint], center: .center, startAngle: .zero, endAngle: .degrees(360 * progress)),
                            style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: tint.opacity(0.55 + 0.25 * breath), radius: 3)
                if !presentation.isFinished {
                    Circle().fill(.white)
                        .frame(width: line * 1.25, height: line * 1.25)
                        .shadow(color: tint, radius: 2.5)
                        .offset(y: -size / 2 + line / 2)
                        .rotationEffect(.degrees(360 * progress))
                } else {
                    Image(systemName: "checkmark").font(.system(size: size * 0.4, weight: .bold)).foregroundStyle(tint)
                        .scaleEffect(burst ? 1 : 0.4).opacity(burst ? 1 : 0)
                }
            }
            .padding(line / 2)
        }
        .frame(width: size, height: size)
        .scaleEffect(presentation.isFinished && burst && !reduceMotion ? 1.12 : 1)
        .onAppear {
            guard presentation.isFinished else { return }
            if reduceMotion { burst = true } else { withAnimation(.spring(response: 0.45, dampingFraction: 0.55)) { burst = true } }
        }
        .accessibilityHidden(true)
    }
}

struct ClosedFocusTime: View {
    let presentation: ClosedFocusPresentation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: -1) {
            Text(presentation.timeText)
                .font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(presentation.isFinished ? DynamacPalette.sunshine
                    : presentation.isBreak ? ClosedFocusStyle.breakColor
                    : presentation.isFinalMinute ? DynamacPalette.sunshine : .white)
                .contentTransition(reduceMotion ? .identity : .numericText())
                .lineLimit(1).minimumScaleFactor(0.8)
            if let caption = presentation.caption {
                Text(caption).font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.62)).lineLimit(1)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: presentation)
    }
}

/// Symmetric closed-notch layout: ring, physical notch, time.
struct ClosedFocusWings: View {
    let presentation: ClosedFocusPresentation
    let closedNotchWidth: CGFloat
    let effectiveHeight: CGFloat

    var body: some View {
        let ring = max(0, effectiveHeight - 12)
        HStack(spacing: 0) {
            ClosedFocusRing(presentation: presentation, size: ring)
                .padding(.leading, ClosedWingMetrics.outerInset)
                .padding(.trailing, ClosedWingMetrics.innerPad)
                .frame(width: ClosedFocusStyle.wingWidth, alignment: .leading)
            PhysicalNotchPlug(width: closedNotchWidth, height: effectiveHeight)
            ClosedFocusTime(presentation: presentation)
                .padding(.leading, ClosedWingMetrics.innerPad)
                .padding(.trailing, ClosedWingMetrics.outerInset)
                .frame(width: ClosedFocusStyle.wingWidth, alignment: .trailing)
        }
        .frame(height: effectiveHeight, alignment: .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(presentation.isFinished ? "Focus session complete"
            : "\(presentation.isBreak ? "Break" : "Focus"), \(presentation.timeText) remaining")
    }
}
