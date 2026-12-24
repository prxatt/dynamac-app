//
//  IntentTodoRow.swift
//

import SwiftUI

struct IntentTodoRow: View {
    let todo: IntentTodoItem
    var active: Bool = false
    var focusProgress: Double = 0
    var completedView: Bool = false
    var timeline: Bool = false
    var referenceNowMinutes: Int?
    let onSelect: () -> Void
    let onToggle: () -> Void

    @ObservedObject private var board = IntentPlanBoard.shared
    @State private var checkPressed = false

    private static let defaultBlockMinutes = 25

    private var accent: Color {
        IntentPalette.categoryColor(todo.category, custom: board.customCategories)
    }

    private var label: String {
        IntentPalette.categoryLabel(todo.category, custom: board.customCategories)
    }

    private var nowMinutes: Int { referenceNowMinutes ?? IntentTime.agendaNowMinutes() }

    private var scheduledMinutes: Int? {
        IntentTime.labelToMinutes(todo.timeLabel ?? "")
    }

    private var isLive: Bool {
        guard let start = scheduledMinutes else { return false }
        let end = start + Self.defaultBlockMinutes
        return nowMinutes >= start && nowMinutes < end
    }

    private var scheduledEndMinutes: Int? {
        scheduledMinutes.map { $0 + Self.defaultBlockMinutes }
    }

    var body: some View {
        Group {
            if timeline {
                timelineRow
            } else {
                fullRow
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
                        } else {
                            categoryPill("Todo")
                        }
                    }
                    Text(todo.title)
                        .font(.system(size: 10, weight: .bold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .foregroundStyle(.white)
                        .strikethrough(todo.done)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if let start = scheduledMinutes, let end = scheduledEndMinutes {
                        HStack {
                            Text(IntentTime.minutesToLabel(start))
                            Spacer(minLength: 4)
                            Text("\(Self.defaultBlockMinutes) Min")
                                .font(.system(size: 6, weight: .bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.black.opacity(0.25)))
                            Spacer(minLength: 4)
                            Text(IntentTime.minutesToLabel(end))
                        }
                        .font(.system(size: 7, weight: .semibold))
                        .foregroundStyle(.white)
                    }

                    if active {
                        IntentFocusStripGrid(progress: focusProgress, active: true)
                        .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(IntentRowHoverStyle())

            checkButton
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(accent))
        .opacity(todo.done && !completedView ? 0.72 : 1)
    }

    private var timelineRow: some View {
        Button(action: onSelect) {
            HStack(spacing: 4) {
                categoryPill(label)
                categoryPill(todo.timeLabel ?? "Todo")
                Text(todo.title)
                    .font(.system(size: 10, weight: .bold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(accent))
            .opacity(todo.done && !completedView ? 0.78 : 1)
        }
        .buttonStyle(IntentRowHoverStyle())
    }

    private var checkButton: some View {
        Button {
            withAnimation(.easeOut(duration: 0.12)) { checkPressed = true }
            onToggle()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { checkPressed = false }
        } label: {
            ZStack {
                Circle()
                    .fill(todo.done ? Color.white.opacity(0.95) : Color.black.opacity(0.2))
                    .overlay {
                        if !todo.done {
                            Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 1.5)
                        }
                    }
                if todo.done {
                    Text("✓")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(accent)
                }
            }
            .frame(width: 20, height: 20)
            .scaleEffect(checkPressed ? 0.95 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(todo.done ? "Mark incomplete" : "Mark complete")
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

struct IntentRowHoverStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        IntentRowHoverBody(configuration: configuration)
    }
}

private struct IntentRowHoverBody: View {
    let configuration: ButtonStyle.Configuration
    @State private var hovered = false

    var body: some View {
        configuration.label
            .brightness(configuration.isPressed ? -0.04 : (hovered ? 0.04 : 0))
            .onHover { hovered = $0 }
    }
}
