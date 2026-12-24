//
//  IntentPlanModels.swift
//  Plan / Intent data types — parity with dynamac-web intent-plan-data.ts
//

import Foundation

enum IntentPlanMode: String, CaseIterable, Identifiable {
    case today
    case calendar

    var id: String { rawValue }
    var label: String {
        switch self {
        case .today: return "Today"
        case .calendar: return "Calendar"
        }
    }
}

enum IntentBuiltinCategory: String, CaseIterable, Codable {
    case work, personal, hobby, activity, holiday, birthday

    var label: String {
        switch self {
        case .work: return "Work"
        case .personal: return "Personal"
        case .hobby: return "Hobby"
        case .activity: return "Activity"
        case .holiday: return "Holiday"
        case .birthday: return "Birthday"
        }
    }
}

struct IntentTaskCategory: Hashable, Codable {
    let rawValue: String

    var builtIn: IntentBuiltinCategory? {
        IntentBuiltinCategory(rawValue: rawValue)
    }

    static let work = IntentTaskCategory(rawValue: "work")
    static let personal = IntentTaskCategory(rawValue: "personal")
    static let hobby = IntentTaskCategory(rawValue: "hobby")
    static let activity = IntentTaskCategory(rawValue: "activity")
    static let holiday = IntentTaskCategory(rawValue: "holiday")
    static let birthday = IntentTaskCategory(rawValue: "birthday")

    static func custom(slug: String) -> IntentTaskCategory {
        IntentTaskCategory(rawValue: "custom-\(slug)")
    }
}

struct IntentCustomCategory: Identifiable, Codable, Equatable {
    var id: String
    var label: String
    var colorHex: String
}

struct IntentTodoItem: Identifiable, Equatable, Codable {
    var id: String
    var title: String
    var done: Bool
    var category: IntentTaskCategory
    var timeLabel: String?
    var dayKey: String?
}

struct IntentScheduledEvent: Identifiable, Equatable, Codable {
    var id: String
    var title: String
    var startMinutes: Int
    var endMinutes: Int
    var category: IntentTaskCategory
    /// Civil all-day marker from EventKit (holidays, birthdays feeds, etc.).
    var isAllDay: Bool = false

    /// Holiday / birthday observances live on the date rail — not the agenda stack.
    var isDayObservance: Bool {
        category.builtIn == .holiday || category.builtIn == .birthday
    }

    /// True midnight→midnight span for All day labels (not holiday category alone).
    var isCivilAllDay: Bool {
        startMinutes <= IntentTime.dayStartMinutes
            && endMinutes >= IntentTime.endOfDayMinutes
    }
}

struct IntentDayBand: Identifiable, Equatable {
    var id: String { key }
    var key: String
    var dayLabel: String
    var date: Int
    var monthLabel: String
    var bandColorHex: String
    var isToday: Bool
    var events: [IntentScheduledEvent]
}

enum IntentFocusableItem: Equatable {
    case event(IntentScheduledEvent)
    case todo(IntentTodoItem)

    var id: String {
        switch self {
        case .event(let e): return e.id
        case .todo(let t): return t.id
        }
    }

    var title: String {
        switch self {
        case .event(let e): return e.title
        case .todo(let t): return t.title
        }
    }

    var category: IntentTaskCategory {
        switch self {
        case .event(let e): return e.category
        case .todo(let t): return t.category
        }
    }
}

enum IntentItemSheetState: Equatable {
    case add(dayKey: String?)
    case todo(id: String)
    case event(id: String, dayKey: String?)
}

enum IntentFocusPhase: String, Equatable {
    case idle, work
    case `break`
}

/// Transient, display-only feedback for focus phase changes. It never affects timing.
struct IntentFocusCue: Equatable {
    enum Kind: Equatable { case breakStarted, focusResumed, finished }
    let kind: Kind
    let at: Date
    let minutes: Int
}

enum IntentTaskStatus: String, CaseIterable {
    case open = "Open"
    case done = "Done"
}

// MARK: - Category resolution

enum IntentCategoryResolver {
    static let customPalette = ["#5c5e5a", "#d4a017", "#2e8b57", "#c45bff", "#e85d75"]

    static func resolveCategory(hint: String) -> IntentTaskCategory {
        let s = hint.lowercased()
        if looksLikeBirthday(title: hint) { return .birthday }
        if looksLikeHoliday(title: hint) { return .holiday }
        if s.range(of: #"\b(ship|review|standup|launch|design|arch|press|core)\b"#, options: .regularExpression) != nil {
            return .work
        }
        if s.range(of: #"\b(wire|checkout|stripe|organize|run|gym|walk|workout)\b"#, options: .regularExpression) != nil {
            return .activity
        }
        if s.range(of: #"\b(demo|record|tab|creative|ui)\b"#, options: .regularExpression) != nil {
            return .hobby
        }
        if s.range(of: #"\b(health|family|personal|yoga)\b"#, options: .regularExpression) != nil {
            return .personal
        }
        return .work
    }

    /// Title heuristics when EventKit parks observances on Work (e.g. Yom Kippur).
    static func looksLikeHoliday(title: String) -> Bool {
        let s = title.lowercased()
        let patterns = [
            #"\bholidays?\b"#,
            #"\byom kippur\b"#,
            #"\brosh hashanah\b"#,
            #"\bpassover\b"#, #"\bpesach\b"#,
            #"\bhanukkah?\b"#, #"\bchanukah\b"#,
            #"\bchristmas\b"#, #"\bxmas\b"#,
            #"\bthanksgiving\b"#,
            #"\bindependence day\b"#, #"\bjuly 4\b"#, #"\b4th of july\b"#,
            #"\bnew year'?s?\b"#,
            #"\bmemorial day\b"#, #"\blabor day\b"#, #"\bjuneteenth\b"#,
            #"\bdiwali\b"#, #"\beid\b"#, #"\beaster\b"#, #"\bgood friday\b"#,
            #"\bveterans?\b"#, #"\bmlk\b"#, #"\bmartin luther\b"#,
            #"\bcolumbus\b"#, #"\bpresidents'? day\b"#,
            #"\bkwanzaa\b"#, #"\bsukk[oô]t\b"#, #"\bpurim\b"#,
        ]
        return patterns.contains { s.range(of: $0, options: .regularExpression) != nil }
    }

    static func looksLikeBirthday(title: String) -> Bool {
        let s = title.lowercased()
        return s.range(of: #"\bbirthdays?\b"#, options: .regularExpression) != nil
    }

    static func customCategoryId(label: String) -> String {
        let slug = label
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: #"[^a-z0-9]+"#, with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return "custom-\(slug.isEmpty ? "category" : slug)"
    }

    static func focusableDurationSeconds(_ item: IntentFocusableItem?) -> Int {
        guard let item else { return 25 * 60 }
        switch item {
        case .event(let event):
            return max(60, IntentTime.eventDurationMinutes(event) * 60)
        case .todo:
            return 25 * 60
        }
    }
}

// MARK: - Time helpers

enum IntentTime {
    /// Default focus window when the day has no early/late outliers (8am–6pm).
    static let calendarTimelineStart = 8 * 60
    static let calendarTimelineEnd = 18 * 60
    /// Hours shown in the viewport before horizontal scrolling (matches classic 8–18 span).
    static let timelineVisibleSpanMinutes = calendarTimelineEnd - calendarTimelineStart
    static let hourMarkers = [8, 11, 14, 17, 18]
    static let timeSliderStart = 6 * 60
    static let timeSliderEnd = 22 * 60
    static let timeSliderStep = 15
    static let dayStartMinutes = 0
    static let dayEndMinutes = 24 * 60 - 1
    /// Exclusive end-of-day bound for same-day agenda windows (midnight).
    static let endOfDayMinutes = 24 * 60

    /// Scrollable day strip bounds — expands when events sit outside the default 8–18 window.
    struct TimelineRange: Equatable {
        var start: Int
        var end: Int

        var span: Int { max(end - start, timelineVisibleSpanMinutes) }

        static let `default` = TimelineRange(
            start: calendarTimelineStart,
            end: calendarTimelineEnd
        )
    }

    /// Demo showcase anchor — Sep 1 2026 @ 2:15 PM (parity with dynamac-web).
    static let demoNowMinutes = 14 * 60 + 15
    static var demoTodayDate: Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 9, day: 1)) ?? Date()
    }

    /// Agenda clock for live/past/upcoming — wall clock on the device.
    static func agendaNowMinutes() -> Int { minutesNow() }

    static func clampMinutes(_ minutes: Int) -> Int {
        let stepped = Int((Double(minutes) / Double(timeSliderStep)).rounded()) * timeSliderStep
        return min(timeSliderEnd, max(timeSliderStart, stepped))
    }

    /// Timed todo is past when its clock time is before the agenda reference clock.
    static func isTodoPast(_ todo: IntentTodoItem, nowMinutes: Int) -> Bool {
        guard let label = todo.timeLabel else { return false }
        guard let mins = labelToMinutes(label) else { return false }
        return mins < nowMinutes
    }

    static func minutesNow(from date: Date = Date()) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    static func minutesToLabel(_ minutes: Int) -> String {
        if minutes >= endOfDayMinutes {
            return "12:00 AM"
        }
        let h24 = minutes / 60
        let m = minutes % 60
        let period = h24 >= 12 ? "PM" : "AM"
        let h12 = h24 % 12 == 0 ? 12 : h24 % 12
        return String(format: "%d:%02d %@", h12, m, period)
    }

    static func eventDurationMinutes(_ event: IntentScheduledEvent) -> Int {
        max(0, event.endMinutes - event.startMinutes)
    }

    /// Spans the whole civil day (midnight→midnight) — holidays, birthdays, etc.
    static func isCivilAllDay(_ event: IntentScheduledEvent) -> Bool {
        event.startMinutes <= dayStartMinutes && event.endMinutes >= endOfDayMinutes
    }

    /// Civil all-day events are never "live" — they'd otherwise match every clock value.
    /// Day observances also never own the Live strip (they live on the date rail).
    static func isEventLive(_ event: IntentScheduledEvent, nowMinutes: Int) -> Bool {
        if isCivilAllDay(event) || event.isDayObservance { return false }
        return nowMinutes >= event.startMinutes && nowMinutes < event.endMinutes
    }

    static func isEventPast(_ event: IntentScheduledEvent, nowMinutes: Int) -> Bool {
        // Civil all-day observances stay current until end of day.
        if event.isDayObservance, event.isCivilAllDay {
            return nowMinutes >= IntentTime.endOfDayMinutes
        }
        return nowMinutes >= event.endMinutes
    }

    static func isEventUpcoming(_ event: IntentScheduledEvent, nowMinutes: Int) -> Bool {
        if event.isDayObservance, event.isCivilAllDay {
            return nowMinutes < IntentTime.dayStartMinutes
        }
        return nowMinutes < event.startMinutes
    }

    static func canFocusEvent(_ event: IntentScheduledEvent, nowMinutes: Int) -> Bool {
        if event.isDayObservance { return false }
        return isEventUpcoming(event, nowMinutes: nowMinutes)
    }

    static func formatBandDate(day: Int, monthLabel: String) -> String {
        let months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
        let monthNum = (months.firstIndex(of: monthLabel) ?? 0) + 1
        return String(format: "%02d.%02d", monthNum, day)
    }

    /// Expand 8–18 to cover early/late timed items (floor/ceil to the hour, ±1h pad).
    static func timelineRange(
        events: [IntentScheduledEvent],
        timedTodoMinutes: [Int] = []
    ) -> TimelineRange {
        var start = calendarTimelineStart
        var end = calendarTimelineEnd

        for event in events where !event.isCivilAllDay && !event.isDayObservance {
            start = min(start, event.startMinutes)
            end = max(end, event.endMinutes)
        }
        for mins in timedTodoMinutes {
            start = min(start, mins)
            end = max(end, mins + 30)
        }

        // Floor / ceil to hour boundaries, then pad one hour so edges aren't flush.
        start = max(dayStartMinutes, (start / 60) * 60 - 60)
        end = min(endOfDayMinutes, ((end + 59) / 60) * 60 + 60)
        if end - start < timelineVisibleSpanMinutes {
            end = min(endOfDayMinutes, start + timelineVisibleSpanMinutes)
        }
        if end - start < timelineVisibleSpanMinutes {
            start = max(dayStartMinutes, end - timelineVisibleSpanMinutes)
        }
        return TimelineRange(start: start, end: end)
    }

    /// Hour ticks across a range (≈ every 2–3h so the ruler stays readable).
    static func hourMarkers(for range: TimelineRange) -> [Int] {
        let span = range.span
        let stepHours: Int = {
            if span <= 10 * 60 { return 2 }
            if span <= 14 * 60 { return 3 }
            return 4
        }()
        var hours: [Int] = []
        var h = range.start / 60
        let endH = range.end / 60
        if range.start % 60 != 0 { h += 1 }
        while h <= endH {
            let mins = h * 60
            if mins >= range.start && mins <= range.end {
                hours.append(h)
            }
            h += stepHours
        }
        if hours.first != range.start / 60 {
            hours.insert(range.start / 60, at: 0)
        }
        let lastHour = range.end == endOfDayMinutes ? 24 : range.end / 60
        if hours.last != lastHour && lastHour * 60 >= range.start {
            // Prefer showing 18/24 style end labels when they land on the range end.
            if range.end % 60 == 0 || range.end == endOfDayMinutes {
                hours.append(min(lastHour, 24))
            }
        }
        // Dedupe + sort
        var seen = Set<Int>()
        return hours.filter { seen.insert($0).inserted }.sorted()
    }

    static func timelinePosition(startMinutes: Int, range: TimelineRange = .default) -> CGFloat {
        let span = CGFloat(range.span)
        guard span > 0 else { return 0 }
        if startMinutes <= range.start { return 0 }
        if startMinutes >= range.end { return 1 }
        return CGFloat(startMinutes - range.start) / span
    }

    /// Hour labels inset so first/last ticks are not clipped at strip edges.
    static func timelineMarkerPosition(startMinutes: Int, range: TimelineRange = .default) -> CGFloat {
        let raw = timelinePosition(startMinutes: startMinutes, range: range)
        let inset: CGFloat = 0.02
        return inset + raw * (1 - inset * 2)
    }

    /// True duration fraction — short meetings stay short (readable min ~48pt handled in UI).
    static func timelineWidth(
        startMinutes: Int,
        endMinutes: Int,
        range: TimelineRange = .default
    ) -> CGFloat {
        let span = CGFloat(range.span)
        guard span > 0 else { return 0.05 }
        let visibleStart = max(startMinutes, range.start)
        let visibleEnd = min(endMinutes, range.end)
        let minutes = max(visibleEnd - visibleStart, 15)
        return min(1, CGFloat(minutes) / span)
    }

    static func isBeforeTimelineWindow(_ minutes: Int, range: TimelineRange = .default) -> Bool {
        minutes < range.start
    }

    static func isAfterTimelineWindow(_ minutes: Int, range: TimelineRange = .default) -> Bool {
        minutes >= range.end
    }

    static func labelToMinutes(_ label: String) -> Int? {
        let trimmed = label.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty || trimmed == "Anytime" { return nil }
        let pattern = #"^(\d{1,2}):(\d{2})\s*(AM|PM)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
              match.numberOfRanges >= 4,
              let hRange = Range(match.range(at: 1), in: trimmed),
              let mRange = Range(match.range(at: 2), in: trimmed),
              let pRange = Range(match.range(at: 3), in: trimmed),
              var h = Int(trimmed[hRange]),
              let m = Int(trimmed[mRange])
        else { return nil }
        let period = trimmed[pRange].uppercased()
        if period == "PM" && h != 12 { h += 12 }
        if period == "AM" && h == 12 { h = 0 }
        return h * 60 + m
    }

    static func dayKey(for date: Date = Date()) -> String {
        IntentCalendarMapper.dayKey(for: date)
    }

    /// Agenda clock for live/past/upcoming — uses full day bounds (0–1440 exclusive end), not the 8–18 timeline window.
    static func referenceMinutesForDay(_ day: IntentDayBand, allDays: [IntentDayBand]) -> Int {
        if day.isToday { return agendaNowMinutes() }
        guard let todayIndex = allDays.firstIndex(where: { $0.isToday }),
              let dayIndex = allDays.firstIndex(where: { $0.key == day.key })
        else { return agendaNowMinutes() }
        if dayIndex < todayIndex { return endOfDayMinutes }
        if dayIndex > todayIndex { return dayStartMinutes }
        return agendaNowMinutes()
    }

    static func defaultEventStartMinutes(nowMinutes: Int? = nil) -> Int {
        clampMinutes((nowMinutes ?? agendaNowMinutes()) + 60)
    }
}
