import Foundation

/// A calendar event or dated reminder, flattened into plain values for the UI.
struct EventModel: Equatable, Identifiable {
    let id: String
    let start: Date
    let end: Date
    let title: String
    let location: String?
    let notes: String?
    let url: URL?
    let isAllDay: Bool
    let type: EventType
    let calendar: CalendarModel
    let participants: [Participant]
    let timeZone: TimeZone?
    let hasRecurrenceRules: Bool
    let priority: Priority?
    /// Someone else's meeting, or a read-only calendar: Dynamac hides it rather than deleting it.
    var isInvitation = false

    func status(at now: Date) -> EventStatus {
        if start > now { return .upcoming }
        if end > now { return .inProgress }
        return .ended
    }

    var eventStatus: EventStatus { status(at: Date()) }

    var attendance: AttendanceStatus {
        if case .event(let status) = type { return status }
        return .unknown
    }

    var isMeeting: Bool { !participants.isEmpty }

    /// Deep link that opens this item in Calendar or Reminders.
    func calendarAppURL() -> URL? {
        let item = CalendarOccurrence.split(id).item
        let encoded = item.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? item
        if type.isReminder {
            return URL(string: "x-apple-reminderkit://remcdreminder/\(encoded)")
        }
        var path = "ical://ekevent"
        if hasRecurrenceRules {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime]
            formatter.timeZone = isAllDay ? (timeZone ?? .current) : TimeZone(secondsFromGMT: 0)
            path += "/" + formatter.string(from: start)
        }
        return URL(string: "\(path)/\(encoded)?method=show&options=more")
    }
}
