import Foundation

/// Every occurrence of a repeating event shares one calendar item id, so Dynamac's ids also carry the
/// occurrence's original date. Edits and deletes then reach the occurrence on screen, not the first one.
enum CalendarOccurrence {
    private static let separator = "@@"

    static func id(item: String, occurrence: Date?) -> String {
        guard let occurrence else { return item }
        return item + separator + String(Int(occurrence.timeIntervalSince1970))
    }

    static func split(_ id: String) -> (item: String, occurrence: Date?) {
        guard let range = id.range(of: separator, options: .backwards),
              let seconds = Double(id[range.upperBound...]) else { return (id, nil) }
        return (String(id[..<range.lowerBound]), Date(timeIntervalSince1970: seconds))
    }
}

/// How long a focus session tied to a meeting lasts: what is left of the meeting.
enum MeetingFocus {
    /// Seconds from now (or from the start, if it has not begun) to the end. Nil for all-day or finished events.
    static func seconds(startMinutes: Int, endMinutes: Int, allDay: Bool,
                        now: Date = Date(), calendar: Calendar = .current) -> Int? {
        guard !allDay, endMinutes > startMinutes else { return nil }
        let parts = calendar.dateComponents([.hour, .minute, .second], from: now)
        let nowMinutes = Double((parts.hour ?? 0) * 60 + (parts.minute ?? 0)) + Double(parts.second ?? 0) / 60
        let from = max(Double(startMinutes), nowMinutes)
        let seconds = Int(((Double(endMinutes) - from) * 60).rounded())
        return seconds >= 60 ? min(seconds, 12 * 3600) : nil
    }
}
