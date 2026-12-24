//
//  IntentLiveStrip.swift
//  Bauhaus block under Now Playing — parity with dynamac-web LiveStrip.tsx
//
//  Chunk E: shared IntentFocusStripGrid motion + row hover style (no layout resize).
//

import SwiftUI

struct IntentLiveStrip: View {
    @ObservedObject private var board = IntentPlanBoard.shared

    private var isWorking: Bool { board.focusPhase == .work }

    /// Re-evaluated every 30 seconds: a meeting starting or about to start publishes nothing on its own.
    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            let live = board.liveEvent
            let upcoming = live == nil ? board.upcomingEvent() : nil
            if isWorking || live != nil || upcoming != nil {
                stripContent(live: live, upcoming: upcoming)
                    .transition(.opacity.combined(with: .offset(y: 4)))
            }
        }
    }

    private func stripContent(live: IntentScheduledEvent?, upcoming: IntentScheduledEvent?) -> some View {
        let shown = live ?? upcoming
        let title = isWorking ? board.focusableLabel : (shown?.title ?? "")
        let category: IntentTaskCategory = isWorking
            ? board.focusableCategory
            : (shown?.category ?? .work)
        let accent = IntentPalette.categoryColor(category, custom: board.customCategories)
        let label = IntentPalette.categoryLabel(category, custom: board.customCategories)
        let meta: String = {
            if isWorking {
                return IntentMiniFocusGrid.formatFocusTime(totalSeconds: board.secondsLeft)
            }
            if let event = shown {
                return IntentTime.minutesToLabel(event.startMinutes)
            }
            return ""
        }()
        let pill = upcoming.map { "IN \(max(1, $0.startMinutes - IntentTime.agendaNowMinutes()))M" } ?? "NOW"
        let caption: String = {
            if isWorking { return "Focus" }
            if let live { return "Until \(IntentTime.minutesToLabel(live.endMinutes))" }
            return "Starting soon"
        }()

        return Button(action: board.jumpToIntent) {
            HStack(spacing: 8) {
                Group {
                    if isWorking {
                        IntentFocusStripGrid(
                            progress: board.progress,
                            active: true,
                            mutedOpacity: 0.25
                        )
                    } else {
                        Text(pill)
                            .font(.system(size: 7, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.black.opacity(0.2)))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 72, alignment: .leading)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(label.uppercased())
                            .font(.system(size: 6, weight: .bold))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.black.opacity(0.2)))
                            .foregroundStyle(.white)
                        Text(title)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    Text(caption)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(meta)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.black.opacity(0.2)))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(accent))
        }
        .buttonStyle(IntentRowHoverStyle())
        .accessibilityLabel("Open Intent — \(title)")
    }
}
