//
//  IntentCompletedList.swift
//

import SwiftUI

struct IntentCompletedTodayList: View {
    @ObservedObject private var board = IntentPlanBoard.shared

    private var day: IntentDayBand { board.selectedBand }

    private var nowMinutes: Int {
        IntentTime.referenceMinutesForDay(day, allDays: board.calendarDays)
    }

    private var completed: [IntentTodoItem] {
        board.todos.filter { $0.done && ($0.dayKey == day.key || ($0.dayKey == nil && day.isToday)) }
    }

    private var pastEvents: [IntentScheduledEvent] {
        day.events.filter { IntentTime.isEventPast($0, nowMinutes: nowMinutes) }
    }

    private var total: Int { completed.count + pastEvents.count }

    var body: some View {
        IntentPanelFrame(variant: .today) {
            HStack(alignment: .top, spacing: 8) {
                IntentTodayDateRail()
                VStack(alignment: .leading, spacing: 6) {
                    Text("COMPLETED · \(total)")
                        .font(.system(size: 6, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(IntentPalette.inkMuted)

                    if total == 0 {
                        Text("Nothing completed yet")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(IntentPalette.inkMuted)
                            .padding(.vertical, 4)
                    } else {
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(spacing: 6) {
                                ForEach(completed) { todo in
                                    IntentTodoRow(
                                        todo: todo,
                                        completedView: true,
                                        onSelect: { board.openTodoSheet(todo.id) },
                                        onToggle: { board.toggleTodo(todo.id) }
                                    )
                                }
                                ForEach(pastEvents) { event in
                                    IntentEventBand(
                                        event: event,
                                        completedView: true,
                                        referenceNowMinutes: nowMinutes,
                                        onSelect: { board.openEventSheet(event.id) },
                                        onPlay: {}
                                    )
                                }
                            }
                        }
                        .frame(maxHeight: .infinity)
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .frame(maxHeight: .infinity)
        }
    }
}

struct IntentCompletedCalendarList: View {
    @ObservedObject private var board = IntentPlanBoard.shared

    private struct DayCompleted {
        let day: IntentDayBand
        let todos: [IntentTodoItem]
        let events: [IntentScheduledEvent]
    }

    private var daysWithCompleted: [DayCompleted] {
        board.calendarDays.compactMap { day in
            let dayTodos = board.todos.filter {
                $0.done && ($0.dayKey == day.key || ($0.dayKey == nil && day.key == board.todayBand.key))
            }
            let dayEvents = day.events.filter {
                IntentTime.isEventPast($0, nowMinutes: IntentTime.referenceMinutesForDay(day, allDays: board.calendarDays))
            }
            guard !dayTodos.isEmpty || !dayEvents.isEmpty else { return nil }
            return DayCompleted(day: day, todos: dayTodos, events: dayEvents)
        }
    }

    private var total: Int {
        daysWithCompleted.reduce(0) { $0 + $1.todos.count + $1.events.count }
    }

    var body: some View {
        IntentPanelFrame(variant: .today) {
            VStack(alignment: .leading, spacing: 4) {
                Text("COMPLETED · \(total)")
                    .font(.system(size: 6, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(IntentPalette.inkMuted)

                if daysWithCompleted.isEmpty {
                    Text("Nothing completed yet")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(IntentPalette.inkMuted)
                        .padding(.vertical, 4)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 4) {
                            ForEach(daysWithCompleted, id: \.day.key) { entry in
                                completedDayBlock(entry)
                            }
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func completedDayBlock(_ entry: DayCompleted) -> some View {
        let nowMinutes = IntentTime.referenceMinutesForDay(entry.day, allDays: board.calendarDays)
        return HStack(alignment: .top, spacing: 8) {
            IntentCalendarDateLabel(day: entry.day)
            VStack(spacing: 4) {
                ForEach(entry.todos) { todo in
                    IntentTodoRow(
                        todo: todo,
                        completedView: true,
                        onSelect: { board.openTodoSheet(todo.id) },
                        onToggle: { board.toggleTodo(todo.id) }
                    )
                }
                ForEach(entry.events) { event in
                    IntentEventBand(
                        event: event,
                        completedView: true,
                        referenceNowMinutes: nowMinutes,
                        onSelect: { board.openEventSheet(event.id, dayKey: entry.day.key) },
                        onPlay: {}
                    )
                }
            }
        }
        .padding(.vertical, 4)
        .overlay(alignment: .bottom) {
            Rectangle().fill(IntentPalette.ink.opacity(0.1)).frame(height: 1)
        }
    }
}
