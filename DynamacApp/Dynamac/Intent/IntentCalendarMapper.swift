//
//  IntentCalendarMapper.swift
//  Maps EventKit + local todos into Intent panel models.
//

import AppKit
import Defaults
import Foundation

enum IntentCalendarMapper {
    private static let bandPalette = ["#5c5e5a", "#d4a017", "#2e8b57", "#c45bff", "#e85d75"]

    private static func monthColorHex(for monthLabel: String) -> String {
        let map: [String: String] = [
            "JAN": "#5b7fd4", "FEB": "#e85d75", "MAR": "#4a9e32", "APR": "#f5c842",
            "MAY": "#9b59b6", "JUN": "#00a8a8", "JUL": "#e04f3d", "AUG": "#ff8c42",
            "SEP": "#f0a030", "OCT": "#8b5a2b", "NOV": "#6b4c9a", "DEC": "#2e5aac",
        ]
        return map[monthLabel] ?? "#c8c4bc"
    }
    private static let dayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    static let horizonDaysBefore = 30
    static let horizonDaysAfter = 30
    /// Total scroll range: 61 days (±30 around today).

    static func sourceCategory(_ model: EventModel) -> IntentTaskCategory {
        IntentTaskCategory(rawValue: "calendar:" + model.calendar.id)
    }

    static func sourceCategories(_ models: [EventModel]) -> [String: IntentCustomCategory] {
        var result: [String: IntentCustomCategory] = [:]
        for model in models {
            let id = sourceCategory(model).rawValue
            let color = model.calendar.color.usingColorSpace(.sRGB) ?? .systemBlue
            let hex = String(format: "#%02x%02x%02x", Int(color.redComponent * 255), Int(color.greenComponent * 255), Int(color.blueComponent * 255))
            result[id] = IntentCustomCategory(id: id, label: model.calendar.title, colorHex: hex)
        }
        return result
    }

    // MARK: - Day keys

    static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 0
        let m = comps.month ?? 0
        let d = comps.day ?? 0
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    static func date(fromDayKey key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    static func startOfDay(_ date: Date, calendar: Calendar = .current) -> Date {
        calendar.startOfDay(for: date)
    }

    // MARK: - Build bands

    static func buildDayBands(
        from models: [EventModel],
        center: Date = Date(),
        calendar: Calendar = .current
    ) -> [IntentDayBand] {
        let todayStart = startOfDay(center, calendar: calendar)
        var days: [IntentDayBand] = []

        for offset in -horizonDaysBefore...horizonDaysAfter {
            guard let day = calendar.date(byAdding: .day, value: offset, to: todayStart) else { continue }
            let isToday = calendar.isDateInToday(day)
            let weekday = calendar.component(.weekday, from: day)
            let dayLabel = dayNames[weekday - 1]
            let dateNum = calendar.component(.day, from: day)
            let month = calendar.shortMonthSymbols[calendar.component(.month, from: day) - 1].uppercased()
            let key = dayKey(for: day, calendar: calendar)
            let colorHex = monthColorHex(for: month)

            let dayEvents = models.compactMap { model -> IntentScheduledEvent? in
                scheduledEvent(from: model, on: day, calendar: calendar)
            }
            .sorted { $0.startMinutes < $1.startMinutes }

            days.append(
                IntentDayBand(
                    key: key,
                    dayLabel: dayLabel,
                    date: dateNum,
                    monthLabel: month,
                    bandColorHex: colorHex,
                    isToday: isToday,
                    events: dayEvents
                )
            )
        }
        return days
    }

    static func emptyTodayBand(for date: Date = Date(), calendar: Calendar = .current) -> IntentDayBand {
        let weekday = calendar.component(.weekday, from: date)
        let dayLabel = dayNames[weekday - 1]
        let month = calendar.shortMonthSymbols[calendar.component(.month, from: date) - 1].uppercased()
        return IntentDayBand(
            key: dayKey(for: date, calendar: calendar),
            dayLabel: dayLabel,
            date: calendar.component(.day, from: date),
            monthLabel: month,
            bandColorHex: monthColorHex(for: month),
            isToday: true,
            events: []
        )
    }

    // MARK: - Events

    static func scheduledEvent(
        from model: EventModel,
        on day: Date,
        calendar: Calendar = .current
    ) -> IntentScheduledEvent? {
        guard model.type.isAgendaEvent else { return nil }
        if model.type.isHoliday && Defaults[.hideHolidays] { return nil }
        // Holidays / birthdays keep their own toggles — don't sweep them under hide-all-day.
        if model.isAllDay && Defaults[.hideAllDayEvents]
            && !model.type.isHoliday && !model.type.isBirthday {
            return nil
        }

        let dayStart = startOfDay(day, calendar: calendar)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return nil }
        guard model.start < dayEnd && model.end > dayStart else { return nil }

        let startMin: Int
        let endMin: Int
        let isObservanceType = model.type.isHoliday || model.type.isBirthday

        if model.isAllDay {
            // Civil all-day observances span midnight→midnight so they don't vanish after 6pm.
            // isEventLive ignores observances so they never steal the Live strip.
            if isObservanceType
                || IntentCategoryResolver.looksLikeHoliday(title: model.title)
                || IntentCategoryResolver.looksLikeBirthday(title: model.title)
                || model.calendar.isHolidayCalendar
                || model.calendar.isBirthdayCalendar {
                startMin = IntentTime.dayStartMinutes
                endMin = IntentTime.endOfDayMinutes
            } else {
                startMin = IntentTime.calendarTimelineStart
                endMin = IntentTime.calendarTimelineEnd
            }
        } else {
            let effectiveStart = max(model.start, dayStart)
            startMin = minutesSinceMidnight(effectiveStart, calendar: calendar)
            if model.end > dayEnd {
                // Continues past midnight — clip to civil end-of-day, not the 8–18 timeline cap.
                endMin = max(startMin + 15, IntentTime.endOfDayMinutes)
            } else {
                let effectiveEnd = max(model.end, effectiveStart)
                var rawEnd = minutesSinceMidnight(effectiveEnd, calendar: calendar)
                // min(model.end, dayEnd) at midnight reads as 0 — don't collapse evening events.
                if rawEnd == 0 && effectiveEnd > effectiveStart {
                    rawEnd = IntentTime.endOfDayMinutes
                }
                endMin = max(startMin + 15, rawEnd)
            }
        }

        let category: IntentTaskCategory
        if model.type.isBirthday || model.calendar.isBirthdayCalendar
            || IntentCategoryResolver.looksLikeBirthday(title: model.title) {
            category = .birthday
        } else if model.type.isHoliday || model.calendar.isHolidayCalendar
            || (model.isAllDay && IntentCategoryResolver.looksLikeHoliday(title: model.title)) {
            category = .holiday
        } else {
            category = IntentEventMetadata.category(from: model.notes, title: model.title, fallback: sourceCategory(model))
        }

        if category.builtIn == .holiday && Defaults[.hideHolidays] { return nil }

        return IntentScheduledEvent(
            id: model.id,
            title: model.title,
            startMinutes: startMin,
            endMinutes: endMin,
            category: category,
            isAllDay: model.isAllDay
        )
    }

    // MARK: - Todos

    static func buildTodos(
        from models: [EventModel],
        planItems: [PlanTodoItem],
        today: Date = Date(),
        calendar: Calendar = .current
    ) -> [IntentTodoItem] {
        let todayKey = dayKey(for: today, calendar: calendar)
        var items: [IntentTodoItem] = []

        for item in planItems {
            let category = item.category.flatMap { IntentTaskCategory(rawValue: $0) }
                ?? IntentCategoryResolver.resolveCategory(hint: item.title)
            items.append(
                IntentTodoItem(
                    id: item.id.uuidString,
                    title: item.title,
                    done: item.isDone,
                    category: category,
                    timeLabel: item.timeLabel,
                    dayKey: item.dayKey ?? todayKey
                )
            )
        }

        for model in models where model.type.isReminder {
            if case .reminder(let completed) = model.type {
                if completed && Defaults[.hideCompletedReminders] { continue }
            }
            let dayKey = Self.dayKey(for: model.start, calendar: calendar)
            let done: Bool
            if case .reminder(let completed) = model.type {
                done = completed
            } else {
                done = false
            }
            let timeLabel = model.isAllDay ? nil : IntentTime.minutesToLabel(
                minutesSinceMidnight(model.start, calendar: calendar)
            )
            items.append(
                IntentTodoItem(
                    id: model.id,
                    title: model.title,
                    done: done,
                    category: IntentEventMetadata.category(from: model.notes, title: model.title, fallback: sourceCategory(model)),
                    timeLabel: timeLabel,
                    dayKey: dayKey
                )
            )
        }

        return items
    }

    static func isLocalTodo(id: String, planItems: [PlanTodoItem]) -> Bool {
        planItems.contains { $0.id.uuidString == id }
    }

    // MARK: - Event write helpers

    static func date(on day: Date, minutes: Int, calendar: Calendar = .current) -> Date {
        let dayStart = startOfDay(day, calendar: calendar)
        return calendar.date(byAdding: .minute, value: minutes, to: dayStart) ?? dayStart
    }

    static func defaultEventStart(on day: Date, calendar: Calendar = .current) -> Date {
        let startMin = IntentTime.defaultEventStartMinutes()
        return date(on: day, minutes: startMin, calendar: calendar)
    }

    // MARK: - Private

    private static func minutesSinceMidnight(_ date: Date, calendar: Calendar) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}
