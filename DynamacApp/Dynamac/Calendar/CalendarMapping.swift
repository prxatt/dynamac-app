import EventKit
import Foundation

/// Pure conversions from EventKit objects to the app's value types.
/// Everything here is stateless and safe to call from any thread.
enum CalendarMapping {
    static func attendance(from status: EKParticipantStatus) -> AttendanceStatus {
        switch status {
        case .accepted: .accepted
        case .tentative: .maybe
        case .declined: .declined
        case .pending: .pending
        default: .unknown
        }
    }

    static func priority(from raw: Int) -> Priority? {
        switch raw {
        case 1...4: .high
        case 5: .medium
        case 6...9: .low
        default: nil
        }
    }

    /// True for events flagged all-day, and for timed events covering whole local days.
    static func coversWholeDays(start: Date, end: Date, flaggedAllDay: Bool, calendar: Calendar = .current) -> Bool {
        if flaggedAllDay { return true }
        guard end > start, calendar.startOfDay(for: start) == start else { return false }
        let lastMoment = end.addingTimeInterval(-1)
        guard let nextMidnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: lastMoment)) else {
            return false
        }
        return nextMidnight == end
    }

    static func participants(of event: EKEvent) -> [Participant] {
        var seen = Set<URL>()
        var result: [Participant] = []
        func add(_ person: EKParticipant, organizer: Bool) {
            guard seen.insert(person.url).inserted else { return }
            let fallback = person.url.absoluteString.replacingOccurrences(of: "mailto:", with: "")
            let name = (person.name?.isEmpty == false ? person.name : nil) ?? fallback
            result.append(Participant(
                name: name,
                status: attendance(from: person.participantStatus),
                isOrganizer: organizer,
                isCurrentUser: person.isCurrentUser
            ))
        }
        let organizerURL = event.organizer?.url
        for attendee in event.attendees ?? [] { add(attendee, organizer: attendee.url == organizerURL) }
        if let organizer = event.organizer { add(organizer, organizer: true) }
        return result
    }

    static func model(from event: EKEvent, calendars: [String: CalendarModel]) -> EventModel? {
        guard let source = event.calendar else { return nil }
        // An organiser's cancellation leaves the event in place, marked cancelled, until the account removes it.
        guard event.status != .canceled else { return nil }
        let owner = calendars[source.calendarIdentifier] ?? CalendarModel(from: source)
        let type: EventType
        if event.birthdayContactIdentifier != nil || owner.isBirthdayCalendar {
            type = .birthday
        } else if owner.isHolidayCalendar {
            type = .holiday
        } else {
            let mine = event.attendees?.first(where: \.isCurrentUser)
            type = .event(mine.map { attendance(from: $0.participantStatus) } ?? .unknown)
        }
        let start = event.startDate ?? Date()
        let end = event.endDate ?? start
        return EventModel(
            id: CalendarOccurrence.id(item: event.calendarItemIdentifier, occurrence: event.occurrenceDate ?? event.startDate),
            start: start,
            end: end,
            title: event.title ?? "",
            location: event.location,
            notes: event.notes,
            url: event.url,
            isAllDay: coversWholeDays(start: start, end: end, flaggedAllDay: event.isAllDay),
            type: type,
            calendar: owner,
            participants: participants(of: event),
            timeZone: zone(event.timeZone, in: owner),
            hasRecurrenceRules: event.isDetached || !(event.recurrenceRules ?? []).isEmpty,
            priority: nil,
            isInvitation: isInvitation(event, calendar: source)
        )
    }

    /// Someone else's meeting: deleting it here would not tell the organiser, so Dynamac hides it instead.
    static func isInvitation(_ event: EKEvent, calendar: EKCalendar) -> Bool {
        guard calendar.allowsContentModifications else { return true }
        guard let attendees = event.attendees, !attendees.isEmpty else { return false }
        if let organizer = event.organizer { return !organizer.isCurrentUser }
        return false
    }

    static func model(from reminder: EKReminder, calendars: [String: CalendarModel],
                      calendar: Calendar = .current) -> EventModel? {
        guard let source = reminder.calendar, let due = reminder.dueDateComponents,
              let dueDate = calendar.date(from: due) else { return nil }
        let owner = calendars[source.calendarIdentifier] ?? CalendarModel(from: source)
        let dayStart = calendar.startOfDay(for: dueDate)
        let allDay = due.hour == nil
        let start = allDay ? dayStart : dueDate
        let end = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? start
        return EventModel(
            id: reminder.calendarItemIdentifier,
            start: start,
            end: end,
            title: reminder.title ?? "",
            location: nil,
            notes: reminder.notes,
            url: reminder.url,
            isAllDay: allDay,
            type: .reminder(completed: reminder.isCompleted),
            calendar: owner,
            participants: [],
            timeZone: zone(reminder.timeZone, in: owner),
            hasRecurrenceRules: !(reminder.recurrenceRules ?? []).isEmpty,
            priority: priority(from: reminder.priority)
        )
    }

    /// Subscribed feeds carry no meaningful zone of their own, so none is reported for them.
    private static func zone(_ candidate: TimeZone?, in owner: CalendarModel) -> TimeZone? {
        owner.isSubscribed ? nil : candidate
    }
}
