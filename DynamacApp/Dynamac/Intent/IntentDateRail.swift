//
//  IntentDateRail.swift
//  Today tab date rail with ‹ › navigation — parity with DateRail.tsx
//  Holidays / birthdays sit under the date as minimal chips (not agenda cards).
//

import Defaults
import SwiftUI

struct IntentDateRail: View {
    let day: IntentDayBand
    var markers: [IntentScheduledEvent] = []
    var compact: Bool = false
    var onPrev: (() -> Void)?
    var onNext: (() -> Void)?
    var canPrev: Bool = false
    var canNext: Bool = false
    var onSelectMarker: ((IntentScheduledEvent) -> Void)?

    @ObservedObject private var board = IntentPlanBoard.shared
    @Default(.weatherEnabled) private var weatherEnabled

    private var showNav: Bool { onPrev != nil && onNext != nil }
    private var railWidth: CGFloat {
        if compact { return 38 }
        // Keep agenda card width stable — markers nest under the date, don't widen the rail.
        return 62
    }

    var body: some View {
        VStack(alignment: compact ? .center : .leading, spacing: 0) {
            VStack(alignment: compact ? .center : .leading, spacing: 2) {
                if compact {
                    Text(String(day.dayLabel.prefix(3)).uppercased())
                        .font(.system(size: 5, weight: .bold))
                        .foregroundStyle(IntentPalette.ink.opacity(0.7))
                } else {
                    Text(day.dayLabel.uppercased())
                        .font(.system(size: 9, weight: .medium))
                        .tracking(0.2)
                        .lineLimit(1).minimumScaleFactor(0.65)
                        .foregroundStyle(IntentPalette.ink.opacity(0.72))
                }

                Text(String(format: "%02d", day.date))
                    .font(.system(size: compact ? 14 : 42, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(IntentPalette.ink)

                Text(day.monthLabel)
                    .font(.system(size: compact ? 7 : 12, weight: .bold))
                    .tracking(0.4)
                    .foregroundStyle(IntentPalette.ink.opacity(0.92))
            }
            .padding(.top, 1)

            if !compact {
                if weatherEnabled {
                    IntentWeatherMini(dayKey: day.key, isToday: day.isToday).padding(.top, 8)
                } else if day.isToday {
                    Rectangle().fill(IntentPalette.ink.opacity(0.3)).frame(width: 24, height: 1).padding(.vertical, 9)
                    Text("Today")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(IntentPalette.ink)
                }
            }
            if !markers.isEmpty, !compact {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(markers.prefix(4)) { marker in
                        markerChip(marker)
                    }
                }
                .padding(.top, 8)
            }

            Spacer(minLength: 0)

            if showNav {
                HStack(spacing: 3) {
                    navButton("‹", action: onPrev!, enabled: canPrev)
                    navButton("›", action: onNext!, enabled: canNext)
                }
            }
        }
        .frame(width: railWidth, alignment: compact ? .center : .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(.trailing, compact ? 0 : 8)
        .padding(.leading, compact ? 0 : 2)
    }

    private func markerChip(_ event: IntentScheduledEvent) -> some View {
        let fill = IntentPalette.categoryColor(event.category, custom: board.customCategories)
        let kind = event.category.builtIn == .birthday ? "BDAY" : "HOL"
        return Button {
            onSelectMarker?(event)
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(kind)
                    .font(.system(size: 5, weight: .heavy))
                    .tracking(0.3)
                    .foregroundStyle(.white.opacity(0.85))
                Text(event.title)
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    // Truncate at word boundaries — never mid-word.
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(fill)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(IntentPalette.categoryLabel(event.category)): \(event.title)")
    }

    private func navButton(_ label: String, action: @escaping () -> Void, enabled: Bool) -> some View {
        Button(action: action) {
            Image(systemName: label == "‹" ? "chevron.left" : "chevron.right")
                .font(.system(size: 9, weight: .semibold))
                .frame(width: 22, height: 22)
                .background(Circle().fill(IntentPalette.ink.opacity(0.12)))
                .foregroundStyle(IntentPalette.ink)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label == "‹" ? "Previous day" : "Next day")
        .opacity(enabled ? 1 : 0.3)
    }
}

struct IntentTodayDateRail: View {
    @ObservedObject private var board = IntentPlanBoard.shared

    private var dayIndex: Int {
        max(0, board.calendarDays.firstIndex(where: { $0.key == board.selectedDayKey }) ?? 0)
    }

    private var day: IntentDayBand {
        board.calendarDays.indices.contains(dayIndex) ? board.calendarDays[dayIndex] : board.todayBand
    }

    private var markers: [IntentScheduledEvent] {
        day.events.filter(\.isDayObservance)
    }

    var body: some View {
        IntentDateRail(
            day: day,
            markers: markers,
            onPrev: {
                let prev = board.calendarDays[safe: dayIndex - 1]
                if let prev { board.setSelectedDayKey(prev.key) }
            },
            onNext: {
                let next = board.calendarDays[safe: dayIndex + 1]
                if let next { board.setSelectedDayKey(next.key) }
            },
            canPrev: dayIndex > 0,
            canNext: dayIndex < board.calendarDays.count - 1,
            onSelectMarker: { event in
                board.openEventSheet(event.id, dayKey: day.key)
            }
        )
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
