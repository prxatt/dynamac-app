//
//  IntentEventBand.swift
//

import SwiftUI

struct IntentEventBand: View {
    let event: IntentScheduledEvent
    var active: Bool = false
    var focusProgress: Double = 0
    var completedView: Bool = false
    var timeline: Bool = false
    var timelineWidth: CGFloat?
    var timelineOffsetX: CGFloat?
    var timelineMinHeight: CGFloat?
    var referenceNowMinutes: Int?
    let onSelect: () -> Void
    let onPlay: () -> Void

    @ObservedObject private var board = IntentPlanBoard.shared
    @State private var playPressed = false
    @State private var playHovered = false

    private var nowMinutes: Int { referenceNowMinutes ?? IntentTime.agendaNowMinutes() }
    private var isLive: Bool { IntentTime.isEventLive(event, nowMinutes: nowMinutes) }
    private var isPast: Bool { IntentTime.isEventPast(event, nowMinutes: nowMinutes) }
    private var showPlay: Bool { IntentTime.canFocusEvent(event, nowMinutes: nowMinutes) && !timeline }

    private var accent: Color {
        IntentPalette.categoryColor(event.category, custom: board.customCategories)
    }

    private var label: String {
        IntentPalette.categoryLabel(event.category, custom: board.customCategories)
    }

    private var duration: Int { IntentTime.eventDurationMinutes(event) }

    private var isCivilAllDay: Bool { event.isCivilAllDay }

    var body: some View {
        Group {
            if timeline {
                timelineRow
            } else {
                fullRow
            }
        }
    }

    private var timeFooter: some View {
        Group {
            if isCivilAllDay {
                Text("All day")
                    .font(.system(size: 7, weight: .semibold))
                    .foregroundStyle(.white)
            } else {
                HStack {
                    Text(IntentTime.minutesToLabel(event.startMinutes))
                    Spacer(minLength: 4)
                    Text("\(duration) Min")
                        .font(.system(size: 6, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.black.opacity(0.25)))
                    Spacer(minLength: 4)
                    Text(IntentTime.minutesToLabel(event.endMinutes))
                }
                .font(.system(size: 7, weight: .semibold))
                .foregroundStyle(.white)
            }
        }
    }

    private var fullRow: some View {
        HStack(alignment: .center, spacing: 10) {
            Button(action: onSelect) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        categoryPill(label)
                        if active {
                            statusPill("Focus")
                        } else if isLive {
                            statusPill("Live")
                        }
                    }
                    Text(event.title)
                        .font(.system(size: 10, weight: .bold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    timeFooter

                    if active {
                        IntentFocusStripGrid(progress: focusProgress, active: true)
                        .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(IntentRowHoverStyle())

            if showPlay { playButton }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(accent))
        .opacity(isPast && !completedView ? 0.72 : 1)
    }

    private var timelineRow: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    if (timelineWidth ?? 200) >= 140 {
                        categoryPill(label)
                        if isLive { statusPill("Live") }
                    }
                    Text(event.title)
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if isCivilAllDay {
                    Text("All day")
                        .font(.system(size: 7, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.95))
                } else if (timelineWidth ?? 200) < 140 {
                    Text(IntentTime.minutesToLabel(event.startMinutes))
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                } else {
                    HStack(spacing: 4) {
                        Text(IntentTime.minutesToLabel(event.startMinutes))
                            .font(.system(size: 7, weight: .semibold))
                        Text("\(duration)m")
                            .font(.system(size: 6, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.black.opacity(0.2)))
                        Text(IntentTime.minutesToLabel(event.endMinutes))
                            .font(.system(size: 7, weight: .semibold))
                    }
                    .foregroundStyle(.white.opacity(0.95))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(
                maxWidth: .infinity,
                minHeight: timelineMinHeight,
                alignment: .leading
            )
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(accent))
            .opacity(isPast && !completedView ? 0.78 : 1)
        }
        .buttonStyle(IntentRowHoverStyle())
        .help("\(label) · \(event.title) · \(IntentTime.minutesToLabel(event.startMinutes)) – \(IntentTime.minutesToLabel(event.endMinutes))")
        .accessibilityLabel("\(label), \(event.title), \(IntentTime.minutesToLabel(event.startMinutes)) to \(IntentTime.minutesToLabel(event.endMinutes))")
        .offset(x: timelineOffsetX ?? 0)
        .zIndex(isLive ? 2 : 1)
    }

    private var playButton: some View {
        Button {
            withAnimation(.easeOut(duration: 0.12)) { playPressed = true }
            onPlay()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { playPressed = false }
        } label: {
            ZStack {
                Circle()
                    .fill(Color.black.opacity(0.3))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
                Text("▶")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.white)
                    .offset(x: 1)
            }
            .frame(width: 24, height: 24)
            .scaleEffect(playPressed ? 0.95 : (playHovered ? 1.05 : 1))
        }
        .buttonStyle(.plain)
        .onHover { playHovered = $0 }
        .accessibilityLabel("Start focus on \(event.title)")
    }

    private func categoryPill(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 6, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Capsule().fill(Color.black.opacity(0.2)))
    }

    private func statusPill(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 6, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Capsule().fill(Color.black.opacity(0.25)))
    }
}
