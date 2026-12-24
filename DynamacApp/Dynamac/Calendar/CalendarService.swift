@preconcurrency import EventKit
import Foundation

/// Thin EventKit wrapper. Each instance owns its own event store, so keep
/// long-lived use to a single instance (the manager's) and let short-lived
/// instances (onboarding) go away after their request.
@MainActor
final class CalendarService: CalendarServiceProviding {
    nonisolated(unsafe) private let store: EKEventStore
    private nonisolated let box: StoreBox

    /// EKEventStore is documented as usable from its fetch callbacks; this box makes that explicit.
    private struct StoreBox: @unchecked Sendable {
        let store: EKEventStore
        init(_ store: EKEventStore) { self.store = store }
    }

    nonisolated init() {
        let store = EKEventStore()
        self.store = store
        self.box = StoreBox(store)
    }

    // MARK: Access

    static func hasFullAccess(to entity: EKEntityType) -> Bool {
        EKEventStore.authorizationStatus(for: entity) == .fullAccess
    }

    func requestAccess(to entity: EKEntityType) async throws -> Bool {
        switch entity {
        case .event: try await store.requestFullAccessToEvents()
        case .reminder: try await store.requestFullAccessToReminders()
        @unknown default: false
        }
    }

    // MARK: Reading

    func calendars() async -> [CalendarModel] {
        var result: [CalendarModel] = []
        for entity in [EKEntityType.event, .reminder] where Self.hasFullAccess(to: entity) {
            result += store.calendars(for: entity).map(CalendarModel.init(from:))
        }
        return result
    }

    func events(from start: Date, to end: Date, calendars ids: [String]) async -> [EventModel] {
        guard !ids.isEmpty, start < end else { return [] }
        let wanted = Set(ids)
        var lookup: [String: CalendarModel] = [:]
        var result: [EventModel] = []

        if Self.hasFullAccess(to: .event) {
            let sources = store.calendars(for: .event).filter { wanted.contains($0.calendarIdentifier) }
            if !sources.isEmpty {
                for source in sources { lookup[source.calendarIdentifier] = CalendarModel(from: source) }
                let predicate = store.predicateForEvents(withStart: start, end: end, calendars: sources)
                result += store.events(matching: predicate).compactMap { CalendarMapping.model(from: $0, calendars: lookup) }
            }
        }

        if Self.hasFullAccess(to: .reminder) {
            let lists = store.calendars(for: .reminder).filter { wanted.contains($0.calendarIdentifier) }
            if !lists.isEmpty {
                for list in lists { lookup[list.calendarIdentifier] = CalendarModel(from: list) }
                result += await dueReminders(in: lists, start: start, end: end, lookup: lookup)
            }
        }
        return result.sorted { $0.start < $1.start }
    }

    /// Incomplete reminders are queried by due date; completed ones only expose a
    /// completion-date query, so look back a week and filter by due date afterwards.
    private func dueReminders(in lists: [EKCalendar], start: Date, end: Date,
                              lookup: [String: CalendarModel]) async -> [EventModel] {
        let pending = store.predicateForIncompleteReminders(withDueDateStarting: start, ending: end, calendars: lists)
        let lookback = Calendar.current.date(byAdding: .day, value: -7, to: start) ?? start
        let done = store.predicateForCompletedReminders(withCompletionDateStarting: lookback, ending: end, calendars: lists)
        async let open = Self.fetch(pending, in: box, lookup: lookup)
        async let closed = Self.fetch(done, in: box, lookup: lookup)
        return (await open + closed).filter { $0.start >= start && $0.start < end }
    }

    /// Bridges the callback API. Mapping happens inside the callback so EventKit
    /// objects never cross a concurrency boundary.
    private nonisolated static func fetch(_ predicate: NSPredicate, in box: StoreBox,
                                          lookup: [String: CalendarModel]) async -> [EventModel] {
        await withCheckedContinuation { continuation in
            box.store.fetchReminders(matching: predicate) { reminders in
                continuation.resume(returning: (reminders ?? []).compactMap {
                    CalendarMapping.model(from: $0, calendars: lookup)
                })
            }
        }
    }

    // MARK: Writing

    @discardableResult
    func createEvent(title: String, start: Date, end: Date, notes: String?, location: String?,
                     calendarID: String?, preferHolidayCalendar: Bool) async throws -> String {
        guard Self.hasFullAccess(to: .event) else { throw CalendarWriteError.noAccess }
        guard let target = destinationCalendar(id: calendarID, preferHoliday: preferHolidayCalendar) else {
            throw CalendarWriteError.noCalendar
        }
        let event = EKEvent(eventStore: store)
        event.calendar = target
        event.title = title
        event.startDate = start
        event.endDate = end
        event.notes = notes
        event.location = location
        try store.save(event, span: .thisEvent, commit: true)
        return event.calendarItemIdentifier
    }

    /// Finds the exact occurrence an id points at. A repeating event's occurrences share one item id, and
    /// `calendarItem(withIdentifier:)` returns only the first of them.
    private func event(withID id: String) -> EKEvent? {
        let (item, occurrence) = CalendarOccurrence.split(id)
        guard let occurrence else { return store.calendarItem(withIdentifier: item) as? EKEvent }
        let window = store.predicateForEvents(withStart: occurrence.addingTimeInterval(-36 * 3600),
                                              end: occurrence.addingTimeInterval(36 * 3600), calendars: nil)
        let matches = store.events(matching: window).filter { $0.calendarItemIdentifier == item }
        return matches.first { abs(($0.occurrenceDate ?? $0.startDate).timeIntervalSince(occurrence)) < 1 }
            ?? (matches.count == 1 ? matches.first : nil)
    }

    /// Asks the accounts (iCloud, Google, Exchange) for changes made elsewhere. Cheap when nothing changed.
    func refreshSources() {
        store.refreshSourcesIfNecessary()
    }

    func updateEvent(id: String, title: String?, start: Date?, end: Date?, notes: String?, location: String?) async throws {
        guard Self.hasFullAccess(to: .event) else { throw CalendarWriteError.noAccess }
        guard let event = event(withID: id) else { throw CalendarWriteError.itemMissing }
        guard event.calendar?.allowsContentModifications == true else { throw CalendarWriteError.readOnly }
        if let title { event.title = title }
        if let start { event.startDate = start }
        if let end { event.endDate = end }
        if let notes { event.notes = notes }
        if let location { event.location = location }
        do {
            try store.save(event, span: .thisEvent, commit: true)
        } catch {
            event.reset()
            throw error
        }
    }

    /// `wholeSeries` removes every occurrence: the series' first occurrence with `.futureEvents`.
    func removeCalendarItem(id: String, wholeSeries: Bool = false) async throws {
        let base = CalendarOccurrence.split(id).item
        let item: EKCalendarItem? = wholeSeries
            ? store.calendarItem(withIdentifier: base)
            : event(withID: id) ?? store.calendarItem(withIdentifier: base)
        guard let item else { throw CalendarWriteError.itemMissing }
        if let event = item as? EKEvent {
            guard event.calendar?.allowsContentModifications == true else { throw CalendarWriteError.readOnly }
            guard Self.hasFullAccess(to: .event) else { throw CalendarWriteError.noAccess }
            try store.remove(event, span: wholeSeries ? .futureEvents : .thisEvent, commit: true)
        } else if let reminder = item as? EKReminder {
            guard Self.hasFullAccess(to: .reminder) else { throw CalendarWriteError.noAccess }
            try store.remove(reminder, commit: true)
        } else {
            throw CalendarWriteError.itemMissing
        }
    }

    func setReminderCompleted(reminderID: String, completed: Bool) async throws {
        let reminder = try reminder(withID: reminderID)
        reminder.isCompleted = completed
        try commit(reminder)
    }

    func updateReminder(id: String, title: String, dueDate: Date, allDay: Bool,
                        notes: String?, completed: Bool) async throws {
        let reminder = try reminder(withID: id)
        reminder.title = title
        if let notes { reminder.notes = notes }
        reminder.isCompleted = completed
        let parts: Set<Calendar.Component> = allDay
            ? [.year, .month, .day]
            : [.year, .month, .day, .hour, .minute]
        reminder.dueDateComponents = Calendar.current.dateComponents(parts, from: dueDate)
        try commit(reminder)
    }

    // MARK: Helpers

    private func reminder(withID id: String) throws -> EKReminder {
        guard Self.hasFullAccess(to: .reminder) else { throw CalendarWriteError.noAccess }
        guard let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else {
            throw CalendarWriteError.itemMissing
        }
        return reminder
    }

    private func commit(_ reminder: EKReminder) throws {
        do {
            try store.save(reminder, commit: true)
        } catch {
            reminder.reset()
            throw error
        }
    }

    /// Picks where a new event goes. Never falls back to Holidays or Birthdays.
    private func destinationCalendar(id: String?, preferHoliday: Bool) -> EKCalendar? {
        let writable = store.calendars(for: .event).filter(\.allowsContentModifications)
        func isSpecial(_ c: EKCalendar) -> Bool {
            let model = CalendarModel(from: c)
            return model.isHolidayCalendar || model.isBirthdayCalendar
        }
        if let id, let match = writable.first(where: { $0.calendarIdentifier == id }) { return match }
        if preferHoliday,
           let holiday = writable.first(where: { CalendarModel(from: $0).isHolidayCalendar }) { return holiday }
        if let fallback = store.defaultCalendarForNewEvents,
           fallback.allowsContentModifications, !isSpecial(fallback) { return fallback }
        return writable.first { !isSpecial($0) }
    }
}
