import AppKit
import EventKit

/// Value snapshot of one EventKit calendar or reminder list.
struct CalendarModel: Equatable, Identifiable {
    let id: String
    let account: String
    let title: String
    let color: NSColor
    let isSubscribed: Bool
    let isReminder: Bool
    let isBirthdayCalendar: Bool
    let isHolidayCalendar: Bool

    init(from calendar: EKCalendar) {
        let source = calendar.source
        let sourceKind = source?.sourceType
        let birthday = sourceKind == .birthdays
        let subscribed = calendar.type == .subscription || (source?.isDelegate ?? false)

        id = calendar.calendarIdentifier
        title = calendar.title
        color = calendar.color ?? .systemBlue
        isSubscribed = subscribed
        isReminder = calendar.allowedEntityTypes.contains(.reminder)
        isBirthdayCalendar = birthday
        isHolidayCalendar = subscribed && !birthday && Self.titleLooksLikeHolidays(calendar.title)
        switch sourceKind {
        case .local?, .subscribed?, .birthdays?, nil:
            account = "Other"
        default:
            account = source?.title ?? "Other"
        }
    }

    /// Title heuristic used for subscribed holiday feeds.
    static func titleLooksLikeHolidays(_ rawTitle: String) -> Bool {
        let t = rawTitle.lowercased()
        return t == "holidays" || t.hasPrefix("holidays ") || t.hasPrefix("us holidays")
            || t.contains("holidays in ") || t == "holiday" || t.hasPrefix("holiday ")
    }
}
