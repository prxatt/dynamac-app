//
//  IntentAgendaHelpers.swift
//  Time-aware agenda + timeline lane packing — parity with intent-plan-data.ts
//

import Foundation

struct IntentTimelinePlacement {
    var lane: Int
    var left: CGFloat
    var width: CGFloat
    var early: Bool
    var late: Bool
    var isLive: Bool
    var laneHeight: CGFloat
}

enum IntentAgendaHelpers {
    private static let timelineLaneHeight: CGFloat = 48
    private static let timelineLiveLaneHeight: CGFloat = 54

    static func sortEventsForAgenda(
        _ events: [IntentScheduledEvent],
        isToday: Bool,
        nowMinutes: Int = IntentTime.agendaNowMinutes()
    ) -> [IntentScheduledEvent] {
        let list = isToday
            ? events.filter { !IntentTime.isEventPast($0, nowMinutes: nowMinutes) }
            : events
        return list.sorted { a, b in
            let aLive = IntentTime.isEventLive(a, nowMinutes: nowMinutes)
            let bLive = IntentTime.isEventLive(b, nowMinutes: nowMinutes)
            if aLive != bLive { return aLive }
            return a.startMinutes < b.startMinutes
        }
    }

    static func filterTodosForAgenda(
        _ todos: [IntentTodoItem],
        dayKey: String,
        isToday: Bool,
        nowMinutes: Int = IntentTime.agendaNowMinutes()
    ) -> (untimed: [IntentTodoItem], timed: [IntentTodoItem]) {
        let forDay = todos.filter {
            !$0.done && ($0.dayKey == dayKey || (isToday && $0.dayKey == nil))
        }
        let untimed = forDay.filter { $0.timeLabel == nil }
        let timed = forDay.filter { todo in
            guard todo.timeLabel != nil else { return false }
            if !isToday { return true }
            return !IntentTime.isTodoPast(todo, nowMinutes: nowMinutes)
        }
        return (untimed, timed)
    }

    static func assignTimelineLanes(
        _ events: [IntentScheduledEvent],
        nowMinutes: Int,
        range: IntentTime.TimelineRange = .default
    ) -> (placements: [String: IntentTimelinePlacement], timelineHeight: CGFloat) {
        let sorted = events.sorted { a, b in
            let aLive = IntentTime.isEventLive(a, nowMinutes: nowMinutes)
            let bLive = IntentTime.isEventLive(b, nowMinutes: nowMinutes)
            if aLive != bLive { return aLive }
            return a.startMinutes < b.startMinutes
        }

        var laneEnds: [Int] = []
        var laneHeights: [CGFloat] = []
        var placements: [String: IntentTimelinePlacement] = [:]

        for event in sorted {
            let live = IntentTime.isEventLive(event, nowMinutes: nowMinutes)
            var lane = 0
            while lane < laneEnds.count && laneEnds[lane] > event.startMinutes {
                lane += 1
            }
            if lane == laneEnds.count {
                laneEnds.append(0)
                laneHeights.append(timelineLaneHeight)
            }
            laneEnds[lane] = event.endMinutes
            if live { laneHeights[lane] = timelineLiveLaneHeight }

            let laneH = live ? timelineLiveLaneHeight : timelineLaneHeight
            placements[event.id] = IntentTimelinePlacement(
                lane: lane,
                left: IntentTime.timelinePosition(startMinutes: event.startMinutes, range: range),
                width: IntentTime.timelineWidth(
                    startMinutes: event.startMinutes,
                    endMinutes: event.endMinutes,
                    range: range
                ),
                early: IntentTime.isBeforeTimelineWindow(event.startMinutes, range: range),
                late: IntentTime.isAfterTimelineWindow(event.startMinutes, range: range),
                isLive: live,
                laneHeight: laneH
            )
        }

        let laneCount = max(laneEnds.count, 1)
        var timelineHeight: CGFloat = 0
        for i in 0..<laneCount {
            timelineHeight += laneHeights.indices.contains(i) ? laneHeights[i] : timelineLaneHeight
        }
        return (placements, max(timelineHeight, timelineLaneHeight))
    }

    static func groupDaysByMonth(_ days: [IntentDayBand]) -> [(monthLabel: String, days: [IntentDayBand])] {
        var groups: [(monthLabel: String, days: [IntentDayBand])] = []
        for day in days {
            if var last = groups.last, last.monthLabel == day.monthLabel {
                last.days.append(day)
                groups[groups.count - 1] = last
            } else {
                groups.append((monthLabel: day.monthLabel, days: [day]))
            }
        }
        return groups
    }

    /// Next events / open to-dos after `dayKey` so an empty day still shows what’s ahead.
    /// Only looks at today and future days — never past agenda or finished today items.
    static func comingUpAfter(
        dayKey: String,
        days: [IntentDayBand],
        todos: [IntentTodoItem],
        limit: Int = 4,
        nowMinutes: Int = IntentTime.agendaNowMinutes()
    ) -> [IntentComingUpEntry] {
        guard limit > 0 else { return [] }
        let todayKey = IntentTime.dayKey()

        var entries: [IntentComingUpEntry] = []

        for day in days {
            // Strictly after the empty day, and never before today.
            guard day.key > dayKey, day.key >= todayKey else { continue }
            for event in day.events.sorted(by: { $0.startMinutes < $1.startMinutes }) {
                // Holidays / birthdays live on the date rail — not Coming up cards.
                if event.isDayObservance { continue }
                // When peeking at today from a past empty day, skip already-finished items.
                if day.key == todayKey, IntentTime.isEventPast(event, nowMinutes: nowMinutes) {
                    continue
                }
                entries.append(
                    IntentComingUpEntry(
                        id: "event-\(day.key)-\(event.id)",
                        dayKey: day.key,
                        day: day,
                        sortMinutes: event.startMinutes,
                        kind: .event(event)
                    )
                )
            }
        }

        let dayByKey = Dictionary(uniqueKeysWithValues: days.map { ($0.key, $0) })
        for todo in todos where !todo.done {
            guard let todoDayKey = todo.dayKey,
                  todoDayKey > dayKey,
                  todoDayKey >= todayKey
            else { continue }
            guard let day = dayByKey[todoDayKey] else { continue }
            if todoDayKey == todayKey, IntentTime.isTodoPast(todo, nowMinutes: nowMinutes) {
                continue
            }
            let mins = IntentTime.labelToMinutes(todo.timeLabel ?? "") ?? IntentTime.endOfDayMinutes
            entries.append(
                IntentComingUpEntry(
                    id: "todo-\(todoDayKey)-\(todo.id)",
                    dayKey: todoDayKey,
                    day: day,
                    sortMinutes: mins,
                    kind: .todo(todo)
                )
            )
        }

        entries.sort {
            if $0.dayKey != $1.dayKey { return $0.dayKey < $1.dayKey }
            return $0.sortMinutes < $1.sortMinutes
        }
        return Array(entries.prefix(limit))
    }
}

struct IntentComingUpEntry: Identifiable, Equatable {
    enum Kind: Equatable {
        case event(IntentScheduledEvent)
        case todo(IntentTodoItem)
    }

    var id: String
    var dayKey: String
    var day: IntentDayBand
    var sortMinutes: Int
    var kind: Kind

    var title: String {
        switch kind {
        case .event(let event): return event.title
        case .todo(let todo): return todo.title
        }
    }

    var category: IntentTaskCategory {
        switch kind {
        case .event(let event): return event.category
        case .todo(let todo): return todo.category
        }
    }

    var timeLabel: String? {
        switch kind {
        case .event(let event):
            if event.isCivilAllDay { return "All day" }
            return IntentTime.minutesToLabel(event.startMinutes)
        case .todo(let todo):
            return todo.timeLabel
        }
    }

    var whenLabel: String {
        if day.isToday { return "Today" }
        let todayKey = IntentTime.dayKey()
        if let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()),
           day.key == IntentCalendarMapper.dayKey(for: tomorrow) {
            return "Tomorrow"
        }
        if day.key > todayKey {
            let weekday = String(day.dayLabel.prefix(3)).uppercased()
            return "\(weekday) \(IntentTime.formatBandDate(day: day.date, monthLabel: day.monthLabel))"
        }
        return "\(String(day.dayLabel.prefix(3)).uppercased()) \(IntentTime.formatBandDate(day: day.date, monthLabel: day.monthLabel))"
    }
}
