import SwiftUI

/// Shared flat rows on the persimmon surface; category color is an identifier, not another card.
struct IntentAgendaRow: View {
    let title: String
    let subtitle: String
    let category: IntentTaskCategory
    var isTodo = false
    var done = false
    var colorOnly = false
    var showEditControl = true
    let onSelect: () -> Void
    var onToggle: (() -> Void)?
    var onFocus: (() -> Void)?
    @ObservedObject private var board = IntentPlanBoard.shared

    var body: some View {
        HStack(spacing: 8) {
            if let onToggle {
                Button(action: onToggle) {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 16, weight: .medium)).frame(width: 22, height: 30)
                }.buttonStyle(.plain)
                    .accessibilityLabel("\(done ? "Mark incomplete" : "Complete task"): \(title)")
            } else {
                Image(systemName: "calendar").font(.system(size: 15, weight: .medium))
                    .frame(width: 22).accessibilityHidden(true)
            }
            Button(action: onSelect) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1).strikethrough(done)
                    Text(subtitle).font(.system(size: 10, weight: .medium)).foregroundStyle(IntentPalette.ink.opacity(0.8)).lineLimit(1)
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("\(title), \(subtitle), \(IntentPalette.categoryLabel(category, custom: board.customCategories))")
                .help("Edit or remove \(isTodo ? "task" : "event")")
                .contextMenu {
                    Button("Edit…", action: onSelect)
                    Button("Remove…", action: onSelect)
                    if let onFocus { Button("Focus on this item", action: onFocus) }
                }
            HStack(spacing: 4) {
                Circle().fill(IntentPalette.categoryColor(category, custom: board.customCategories)).frame(width: colorOnly ? 10 : 6, height: colorOnly ? 10 : 6)
                if !colorOnly { Text(IntentPalette.categoryLabel(category, custom: board.customCategories)).font(.system(size: 10, weight: .medium)).lineLimit(1) }
            }.frame(maxWidth: colorOnly ? 10 : 64, alignment: .trailing)
                .accessibilityLabel(IntentPalette.categoryLabel(category, custom: board.customCategories))
                .accessibilityHidden(colorOnly)
            if showEditControl { Button(action: onSelect) { Image(systemName: "pencil").font(.system(size: 10)).frame(width: 22, height: 28) }
                .buttonStyle(.plain).accessibilityLabel("Edit or remove \(title)") }
            if !isTodo, let onFocus {
                Button(action: onFocus) { Image(systemName: "play.fill").font(.system(size: 10)).frame(width: 22, height: 28) }
                    .buttonStyle(.plain).accessibilityLabel("Start focus on \(title)")
            }
        }
        .foregroundStyle(IntentPalette.ink)
        .padding(.vertical, 8)
        .frame(minHeight: 43)
        .overlay(alignment: .bottom) { Rectangle().fill(IntentPalette.ink.opacity(0.15)).frame(height: 0.5) }
        .accessibilityElement(children: .contain)
    }
}

struct IntentDayAgenda: View {
    let day: IntentDayBand
    var showDateRail = false
    @ObservedObject private var board = IntentPlanBoard.shared
    private var now: Int { IntentTime.referenceMinutesForDay(day, allDays: board.calendarDays) }
    private var events: [IntentScheduledEvent] {
        IntentAgendaHelpers.sortEventsForAgenda(day.events.filter { !$0.isDayObservance }, isToday: day.isToday, nowMinutes: now)
    }
    private var todos: [IntentTodoItem] {
        board.todos.filter { !$0.done && ($0.dayKey == day.key || (day.isToday && $0.dayKey == nil)) }
            .sorted { (IntentTime.labelToMinutes($0.timeLabel ?? "") ?? Int.max) < (IntentTime.labelToMinutes($1.timeLabel ?? "") ?? Int.max) }
    }
    private var upcoming: [IntentComingUpEntry] {
        IntentAgendaHelpers.comingUpAfter(dayKey: day.key, days: board.calendarDays, todos: board.todos, limit: 3)
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                if !showDateRail {
                    ForEach(day.events.filter(\.isDayObservance)) { event in
                        IntentAgendaRow(title: event.title, subtitle: "All day", category: event.category,
                            onSelect: { board.openEventSheet(event.id, dayKey: day.key) })
                    }
                }
                ForEach(events) { event in
                    IntentAgendaRow(title: event.title,
                        subtitle: event.isCivilAllDay ? "All day" : "\(IntentTime.minutesToLabel(event.startMinutes)) – \(IntentTime.minutesToLabel(event.endMinutes))",
                        category: event.category,
                        onSelect: { board.openEventSheet(event.id, dayKey: day.key) },
                        onFocus: IntentTime.canFocusEvent(event, nowMinutes: now) ? { board.startFocus(on: event) } : nil)
                }
                ForEach(todos) { todo in
                    IntentAgendaRow(title: todo.title, subtitle: todo.timeLabel ?? "To-do", category: todo.category,
                        isTodo: true, done: todo.done, onSelect: { board.openTodoSheet(todo.id) },
                        onToggle: { board.toggleTodo(todo.id) }, onFocus: { board.startFocus(item: .todo(todo)) })
                }
                if events.isEmpty && todos.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(day.isToday ? "Your day is clear." : "Nothing planned.").font(.system(size: 14, weight: .semibold))
                        Button("Add a task or event") { board.openAddSheet() }
                            .font(.system(size: 11, weight: .medium)).buttonStyle(.plain).underline()
                    }.foregroundStyle(IntentPalette.ink).padding(.vertical, 6)
                    if showDateRail, !upcoming.isEmpty {
                        Text("Coming up").font(.system(size: 10, weight: .semibold)).foregroundStyle(IntentPalette.ink.opacity(0.8)).padding(.top, 10)
                        ForEach(upcoming) { entry in
                            Button {
                                board.setSelectedDayKey(entry.dayKey)
                                switch entry.kind {
                                case .event(let event): board.openEventSheet(event.id, dayKey: entry.dayKey)
                                case .todo(let todo): board.openTodoSheet(todo.id)
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(entry.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                                    Text([entry.whenLabel, entry.timeLabel].compactMap { $0 }.joined(separator: " · "))
                                        .font(.system(size: 10)).foregroundStyle(IntentPalette.ink.opacity(0.8))
                                }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8).contentShape(Rectangle())
                            }.buttonStyle(.plain).foregroundStyle(IntentPalette.ink)
                                .overlay(alignment: .bottom) { Rectangle().fill(IntentPalette.ink.opacity(0.15)).frame(height: 0.5) }
                        }
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
