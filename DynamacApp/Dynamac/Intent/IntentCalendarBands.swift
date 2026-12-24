import SwiftUI

/// Vertical days, each with its own row of plans. A header names the day in view and steps between days.
struct IntentCalendarBands: View {
    var minimal = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var board = IntentPlanBoard.shared
    @State private var visibleDay: String?

    init(minimal: Bool = false) {
        self.minimal = minimal
        // Seed the position before layout; a nil position initially reports the
        // first loaded day and can overwrite the user's selected date.
        _visibleDay = State(initialValue: IntentPlanBoard.shared.selectedDayKey)
    }

    private var currentIndex: Int? {
        board.calendarDays.firstIndex { $0.key == (visibleDay ?? board.selectedDayKey) }
    }

    var body: some View {
        IntentPanelFrame(variant: .calendar) {
            VStack(alignment: .leading, spacing: 6) {
                header
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(board.calendarDays) { day in
                            dayRow(day).id(day.key)
                        }
                    }.scrollTargetLayout()
                }
                .scrollPosition(id: $visibleDay, anchor: .top)
                .onChange(of: visibleDay) { _, key in
                    if let key { board.setSelectedDayKey(key) }
                }
            }
        }
    }

    private var header: some View {
        let day = currentIndex.map { board.calendarDays[$0] } ?? board.selectedBand
        return HStack(spacing: 6) {
            Text("\(day.dayLabel), \(day.monthLabel.capitalized) \(day.date)")
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(IntentPalette.ink).lineLimit(1)
            Spacer(minLength: 4)
            stepButton("chevron.left", label: "Previous day", delta: -1)
            stepButton("chevron.right", label: "Next day", delta: 1)
        }
    }

    private func stepButton(_ symbol: String, label: String, delta: Int) -> some View {
        let target = currentIndex.map { $0 + delta }
        let enabled = target.map { board.calendarDays.indices.contains($0) } ?? false
        return Button { step(delta) } label: {
            Image(systemName: symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(IntentPalette.ink)
                .frame(width: 28, height: 24)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(0.25)))
        }
        .buttonStyle(.plain).disabled(!enabled).opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(label)
    }

    private func step(_ delta: Int) {
        guard let index = currentIndex, board.calendarDays.indices.contains(index + delta) else { return }
        let key = board.calendarDays[index + delta].key
        withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0)) { visibleDay = key }
        board.setSelectedDayKey(key)
    }

    private func dayRow(_ day: IntentDayBand) -> some View {
        let tasks = board.todos.filter { !$0.done && ($0.dayKey == day.key || (day.isToday && $0.dayKey == nil)) }
            .sorted { (IntentTime.labelToMinutes($0.timeLabel ?? "") ?? Int.max) < (IntentTime.labelToMinutes($1.timeLabel ?? "") ?? Int.max) }
        let selected = (visibleDay ?? board.selectedDayKey) == day.key
        return HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text(day.isToday ? "Today" : String(day.dayLabel.prefix(3))).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                Text("\(day.date)").font(.system(size: 30, weight: .bold)).monospacedDigit()
                Text(day.monthLabel).font(.system(size: 10, weight: .semibold)).lineLimit(1)
            }.frame(width: 52, alignment: .leading)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(day.events.sorted { $0.startMinutes < $1.startMinutes }) { event in
                        IntentCalendarDayCard(title: event.title,
                            subtitle: event.isAllDay ? "All day" : "\(IntentTime.minutesToLabel(event.startMinutes)) – \(IntentTime.minutesToLabel(event.endMinutes))",
                            category: event.category, kindLabel: "Event",
                            onSelect: { board.openEventSheet(event.id, dayKey: day.key) })
                            .frame(width: 236)
                    }
                    ForEach(tasks) { todo in
                        IntentCalendarDayCard(title: todo.title, subtitle: todo.timeLabel ?? "Anytime", category: todo.category,
                            kindLabel: "To-do", onSelect: { board.openTodoSheet(todo.id) },
                            onToggle: { board.toggleTodo(todo.id) }, onFocus: { board.startFocus(item: .todo(todo)) })
                            .frame(width: 236)
                    }
                    if day.events.isEmpty && tasks.isEmpty {
                        Text("Nothing planned").font(.system(size: 12, weight: .medium)).opacity(0.8)
                            .frame(width: 200, height: 62, alignment: .leading)
                    }
                }.padding(.bottom, 4)
            }
        }
        .foregroundStyle(IntentPalette.ink)
        .padding(.vertical, 9).padding(.horizontal, 8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(selected ? 0.15 : 0)))
        .overlay(alignment: .bottom) { Rectangle().fill(IntentPalette.ink.opacity(0.15)).frame(height: 0.5).padding(.horizontal, 8) }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: selected)
    }
}
