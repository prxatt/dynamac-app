import EventKit
import Foundation

/// The slice of calendar access that callers (and test doubles) rely on.
@MainActor
protocol CalendarServiceProviding {
    func requestAccess(to entity: EKEntityType) async throws -> Bool
    func calendars() async -> [CalendarModel]
    func events(from start: Date, to end: Date, calendars ids: [String]) async -> [EventModel]
    func updateEvent(id: String, title: String?, start: Date?, end: Date?, notes: String?, location: String?) async throws
}
