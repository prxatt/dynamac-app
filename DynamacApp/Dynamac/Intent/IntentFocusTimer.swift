import SwiftUI

struct IntentFocusTimer: View {
    @ObservedObject private var board = IntentPlanBoard.shared
    @ObservedObject private var coordinator = DynamacViewCoordinator.shared
    @EnvironmentObject private var vm: DynamacViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragStartMinutes: Int?

    private var motionActive: Bool { !reduceMotion && vm.notchState == .open && coordinator.currentView == .intent }
    private var running: Bool { board.focusPhase != .idle }
    private var isBreak: Bool { board.focusPhase == .break }
    private var blockMinutes: Int { isBreak ? 5 : board.configuredFocusMinutes }
    private var completedMinutes: Int {
        running ? FocusMinuteBlocks(minutes: blockMinutes).completed(secondsRemaining: isBreak ? board.breakSecondsLeft : board.secondsLeft) : 0
    }
    private var celebrating: Bool { !running && board.focusCue?.kind == .finished }
    /// Fraction of the current minute already elapsed; fills the in-progress cell.
    private var partialMinute: Double {
        guard running else { return 0 }
        let total = blockMinutes * 60
        let remaining = min(total, max(0, isBreak ? board.breakSecondsLeft : board.secondsLeft))
        return Double((total - remaining) % 60) / 60
    }
    private var finalMinute: Bool { board.focusPhase == .work && board.secondsLeft <= 60 }
    private var time: String {
        FocusCountdown.displayTime(seconds: isBreak ? board.breakSecondsLeft : running ? board.secondsLeft : board.configuredFocusMinutes * 60)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                if celebrating {
                    Label("Complete", systemImage: "checkmark.circle.fill").font(.system(size: 14, weight: .semibold)).fixedSize()
                        .foregroundStyle(DynamacPalette.sunshine).transition(.opacity)
                } else {
                    Text(isBreak ? "Break" : "Focus").font(.system(size: 14, weight: .semibold)).fixedSize()
                }
                Spacer()
                if running {
                    Text(time).font(.system(size: 22, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                        .foregroundStyle(finalMinute ? DynamacPalette.sunshine : .white)
                        .contentTransition(reduceMotion ? .identity : .numericText())
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: time)
                        .accessibilityLabel("Time remaining \(time)")
                } else if celebrating {
                    Text("\(board.focusCue?.minutes ?? board.configuredFocusMinutes) min focused").font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                } else {
                    Text(board.focusIsMeetingBound ? "No breaks" : "5 min breaks").font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
            .foregroundStyle(.white)
            if running {
                IntentFocusPattern(minutes: blockMinutes, completedMinutes: completedMinutes,
                    animated: motionActive, seed: board.focusVisualSeed, epoch: board.focusVisualEpoch,
                    isBreak: isBreak, partial: partialMinute)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Focus progress")
                    .accessibilityValue("\(completedMinutes) of \(blockMinutes) minutes completed")
            } else {
                durationControl
                if let until = untilSuggestion, until.minutes != board.configuredFocusMinutes || !board.focusIsMeetingBound, !celebrating {
                    untilChip(until).frame(height: 28)
                } else {
                    IntentFocusPattern(minutes: blockMinutes, completedMinutes: celebrating ? blockMinutes : 0, animated: motionActive,
                        seed: board.focusVisualSeed, epoch: board.focusVisualEpoch, idle: !celebrating)
                        .frame(maxWidth: .infinity).frame(height: 28)
                        .accessibilityHidden(true)
                }
                Spacer(minLength: 0)
            }
            primaryAction
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(IntentColoredSurface(fill: isBreak ? IntentPalette.breakCardFill : DynamacPalette.cobalt))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(isBreak ? "Break timer" : "Focus timer")
    }

    /// One tap sets the duration so focus ends before the next meeting starts.
    private var untilSuggestion: FocusUntilPolicy.Suggestion? {
        FocusUntilPolicy.suggestion(
            events: board.todayBand.events.map {
                .init(id: $0.id, title: $0.title, startMinutes: $0.startMinutes, endMinutes: $0.endMinutes,
                      isAllDay: $0.isAllDay, isObservance: $0.isDayObservance)
            },
            nowMinutes: IntentTime.agendaNowMinutes())
    }

    private func untilChip(_ until: FocusUntilPolicy.Suggestion) -> some View {
        Button { board.setFocusUntilEvent(minutes: until.minutes) } label: {
            HStack(spacing: 5) {
                Image(systemName: "calendar").font(.system(size: 9, weight: .semibold))
                Text("Until \(until.title) · \(IntentTime.minutesToLabel(until.startMinutes))")
                    .font(.system(size: 10, weight: .semibold)).lineLimit(1).truncationMode(.tail)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 26)
            .background(Capsule().fill(.white.opacity(0.16)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Focus until \(until.title) at \(IntentTime.minutesToLabel(until.startMinutes)), \(until.minutes) minutes")
        .help("Set focus to \(until.minutes) minutes so it ends before \(until.title)")
    }

    private var durationControl: some View {
        HStack(spacing: 4) {
            adjustment("minus", label: "Decrease focus duration") { board.adjustFocusMinutes(-5) }
                .disabled(board.configuredFocusMinutes <= FocusDurationControl.minimum)
            Text(time)
                .font(.system(size: 48, weight: .bold)).tracking(-1.2).monospacedDigit()
                .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, minHeight: 50)
                .contentShape(Rectangle())
                .focusable()
                .onKeyPress(.leftArrow) { board.adjustFocusMinutes(-5); return .handled }
                .onKeyPress(.rightArrow) { board.adjustFocusMinutes(5); return .handled }
                .gesture(DragGesture(minimumDistance: 3)
                    .onChanged { value in
                        guard !running else { return }
                        if dragStartMinutes == nil { dragStartMinutes = board.configuredFocusMinutes }
                        board.setFocusMinutes(FocusDurationControl.scrubbed(from: dragStartMinutes ?? 25, translation: value.translation.width))
                    }
                    .onEnded { _ in dragStartMinutes = nil })
                .accessibilityLabel("Focus duration")
                .accessibilityValue("\(board.configuredFocusMinutes) minutes")
                .accessibilityHint("Use left and right arrow keys, drag, or use the minus and plus buttons")
                .accessibilityAdjustableAction { direction in
                    if direction == .increment { board.adjustFocusMinutes(5) }
                    else if direction == .decrement { board.adjustFocusMinutes(-5) }
                }
                .help("Drag or use left and right arrow keys to change duration")
            adjustment("plus", label: "Increase focus duration") { board.adjustFocusMinutes(5) }
                .disabled(board.configuredFocusMinutes >= FocusDurationControl.maximum)
        }
    }

    private func adjustment(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white).frame(width: 28, height: 32)
                .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.12)))
        }.buttonStyle(.plain).accessibilityLabel(label)
    }

    private var primaryAction: some View {
        Button {
            if isBreak { board.skipBreak() }
            else if running { board.endFocus(completeTodo: false) }
            else { board.startFocus(item: nil) }
        } label: {
            HStack(spacing: 7) {
                if !running { Image(systemName: "play.fill").font(.system(size: 11)) }
                Text(isBreak ? "Continue focus" : running ? "End session" : "Start")
                    .font(.system(size: 12, weight: .semibold))
            }
            .frame(maxWidth: .infinity).frame(height: 29)
            .foregroundStyle(running ? .white : IntentPalette.ink)
            .background(RoundedRectangle(cornerRadius: 10).fill(running ? Color.white.opacity(0.16) : DynamacPalette.sunshine))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isBreak ? "Continue focus" : running ? "End focus session" : "Start focus")
        .accessibilityHint(isBreak ? "Skip the remaining break and resume work" : "")
        .contextMenu {
            if board.focusPhase == .work, case .todo = board.linkedItem {
                Button("Complete task and end focus") { board.endFocus(completeTodo: true) }
            }
        }
    }
}

/// Seeded visual sequences are decorative; the deadline-driven number is the actual clock.
private struct IntentFocusPattern: View {
    var minutes: Int
    var completedMinutes: Int
    var animated: Bool
    var seed: Int
    var epoch: Date
    var compact = false
    var isBreak = false
    var idle = false
    var partial: Double = 0
    @State private var visible = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let blocks = FocusMinuteBlocks(minutes: minutes)
                TimelineView(.animation(minimumInterval: 0.1, paused: !animated || !visible || reduceMotion)) { timeline in
            Canvas { context, size in
                let gap: CGFloat = compact ? 1 : 3
                let layout = blocks.layout(width: Double(size.width), height: Double(size.height), gap: Double(gap))
                let columns = layout.columns, rows = layout.rows
                let side = CGFloat(layout.side)
                let completed: Set<Int> = completedMinutes > 0 ? Set(blocks.completionOrder(seed: seed, layoutColumns: columns).prefix(completedMinutes)) : []
                let width = side * CGFloat(columns) + gap * CGFloat(columns - 1)
                let height = side * CGFloat(rows) + gap * CGFloat(rows - 1)
                let origin = CGPoint(x: (size.width - width) / 2, y: (size.height - height) / 2)
                let t = animated && !reduceMotion ? max(0, timeline.date.timeIntervalSince(epoch)) : 0
                let cycle = idle ? Int(t / 36) : 0
                let morph = idle ? max(0, min(1, (t.truncatingRemainder(dividingBy: 36) - 24) / 12)) : 0
                let blend = morph * morph * (3 - 2 * morph)
                // A 12-second breath moves through one stable spatial composition.
                // A completed whole minute makes exactly one cell fully opaque.
                let breath = (1 - cos(t * .pi / (isBreak ? 9 : 6))) / 2
                let lit = isBreak ? IntentPalette.breakBlockLit : DynamacPalette.sunshine
                let order = blocks.completionOrder(seed: seed, layoutColumns: columns)
                let current = completedMinutes < blocks.count && completedMinutes >= 0 && !idle ? order[completedMinutes] : -1
                let glowing = blocks.count <= 60
                for index in 0..<blocks.count {
                        let row = index / columns, col = index % columns
                        let from = blocks.spatialOrder(index: index, seed: seed + cycle * 3, layoutColumns: columns)
                        let to = blocks.spatialOrder(index: index, seed: seed + (cycle + 1) * 3, layoutColumns: columns)
                        let position = from + (to - from) * blend
                        let contour = (1 + cos((position - breath * 0.35) * .pi * 2)) / 2
                        let energy = completed.contains(index) ? 1.0
                            : !animated || reduceMotion ? 0.42
                            : idle ? 0.08 + 0.82 * contour * (0.45 + 0.55 * breath)
                            : 0.05 + 0.3 * contour * (0.4 + 0.6 * breath)
                        let cellsInRow = min(columns, blocks.count - row * columns)
                        let rowInset = CGFloat(columns - cellsInRow) * (side + gap) / 2
                        let rect = CGRect(x: origin.x + rowInset + CGFloat(col) * (side + gap), y: origin.y + CGFloat(row) * (side + gap), width: side, height: side)
                        let path = Path(roundedRect: rect, cornerRadius: min(3, side * 0.16))
                        context.fill(path, with: .color(Color.white.opacity(0.16)))
                        if glowing && energy > 0.9 && !reduceMotion {
                            var bloom = context
                            bloom.addFilter(.blur(radius: side * 0.45))
                            bloom.fill(path, with: .color(lit.opacity(0.45 + 0.2 * breath)))
                        }
                        context.fill(path, with: .color(lit.opacity(energy)))
                        if index == current && partial > 0 {
                            // The open minute fills upward, second by second.
                            let h = side * CGFloat(partial)
                            let fill = CGRect(x: rect.minX, y: rect.maxY - h, width: side, height: h)
                            var open = context
                            open.clip(to: path)
                            open.fill(Path(fill), with: .color(lit.opacity(0.95)))
                            context.stroke(path, with: .color(.white.opacity(0.35 + 0.35 * breath)), lineWidth: 1)
                        }
                }
            }
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .allowsHitTesting(false)
    }
}
