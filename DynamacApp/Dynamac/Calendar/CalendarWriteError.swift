import Foundation

enum CalendarWriteError: LocalizedError {
    case noAccess
    case noCalendar
    case itemMissing
    case readOnly

    var errorDescription: String? {
        switch self {
        case .noAccess:
            return "DynaMac doesn’t have access. Open System Settings > Privacy & Security > Calendars or Reminders and allow full access."
        case .noCalendar:
            return "No writable calendar found."
        case .itemMissing:
            return "That item no longer exists. Refresh and try again."
        case .readOnly:
            return "This calendar can’t be changed from here. Change it in Calendar."
        }
    }
}
