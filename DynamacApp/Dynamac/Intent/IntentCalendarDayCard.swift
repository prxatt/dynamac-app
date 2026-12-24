import SwiftUI

/// One plan in the calendar: title, time, and what kind of plan it is with its category.
/// Mirrors the website's calendar so the app and its preview read the same.
struct IntentCalendarDayCard: View {
    let title: String
    let subtitle: String
    let category: IntentTaskCategory
    let kindLabel: String
    var done = false
    let onSelect: () -> Void
    var onToggle: (() -> Void)?
    var onFocus: (() -> Void)?

    @ObservedObject private var board = IntentPlanBoard.shared
    @State private var hovered = false

    /// To-dos are open outlines you can tick; events are solid blocks of time.
    private var isTodo: Bool { onToggle != nil }
    private var categoryName: String { IntentPalette.categoryLabel(category, custom: board.customCategories) }

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1).strikethrough(done)
                    .padding(.trailing, onToggle == nil && onFocus == nil ? 0 : 44)
                Text(subtitle).font(.system(size: 11, weight: .medium)).opacity(0.82).lineLimit(1)
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    Circle().fill(IntentPalette.categoryColor(category, custom: board.customCategories)).frame(width: 7, height: 7)
                    Text("\(kindLabel) · \(categoryName)").font(.system(size: 10, weight: .medium)).lineLimit(1)
                }
            }
            .foregroundStyle(IntentPalette.ink)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 62, alignment: .topLeading)
            .background {
                let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                if isTodo {
                    shape.strokeBorder(IntentPalette.ink.opacity(hovered ? 0.5 : 0.32), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .background(shape.fill(.white.opacity(hovered ? 0.12 : 0)))
                } else {
                    shape.fill(.white.opacity(hovered ? 0.36 : 0.25))
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 0) {
                if let onToggle {
                    Button(action: onToggle) {
                        Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.system(size: 14, weight: .medium))
                            .frame(width: 22, height: 24)
                    }.buttonStyle(.plain).accessibilityLabel("\(done ? "Mark incomplete" : "Complete task"): \(title)")
                }
                if let onFocus {
                    Button(action: onFocus) {
                        Image(systemName: "play.fill").font(.system(size: 10)).frame(width: 22, height: 24)
                    }.buttonStyle(.plain).accessibilityLabel("Start focus on \(title)")
                }
            }
            .foregroundStyle(IntentPalette.ink).padding(.top, 5).padding(.trailing, 6)
        }
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.15), value: hovered)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title), \(subtitle), \(kindLabel), \(categoryName)")
        .help("Edit or remove \(kindLabel.lowercased())")
        .contextMenu {
            Button("Edit…", action: onSelect)
            Button("Remove…", action: onSelect)
            if let onFocus { Button("Focus on this item", action: onFocus) }
        }
    }
}
