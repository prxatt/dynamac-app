import Foundation

enum EventType: Equatable {
    case event(AttendanceStatus)
    case birthday
    case holiday
    case reminder(completed: Bool)

    var isReminder: Bool {
        guard case .reminder = self else { return false }
        return true
    }
    var isBirthday: Bool { self == .birthday }
    var isHoliday: Bool { self == .holiday }

    /// Anything that belongs on an agenda: events, birthdays and holidays, never reminders.
    var isAgendaEvent: Bool { !isReminder }
}

enum AttendanceStatus: Comparable {
    case accepted, maybe, declined, pending, unknown

    private var rank: Int {
        switch self {
        case .accepted: 0
        case .maybe: 1
        case .declined: 2
        case .pending: 3
        case .unknown: 4
        }
    }

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rank < rhs.rank }
}

enum EventStatus { case upcoming, inProgress, ended }

struct Participant: Hashable {
    let name: String
    let status: AttendanceStatus
    let isOrganizer: Bool
    let isCurrentUser: Bool
}

enum Priority { case high, medium, low }
