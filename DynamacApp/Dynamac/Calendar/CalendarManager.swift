import AppKit
import Combine
import Defaults
import EventKit
import Foundation

/// Single source of truth for calendar and reminder state.
///
/// Nothing is fetched until access has been granted, only a bounded window of
/// events is held in memory, and store-change bursts are coalesced into one
/// refresh. Only the two `check...Authorization` calls ever prompt.
@MainActor
final class CalendarManager: ObservableObject {
    static let shared = CalendarManager()

    @Published private(set) var events: [EventModel] = []
    @Published private(set) var intentEvents: [EventModel] = []
    @Published private(set) var allCalendars: [CalendarModel] = []
    @Published private(set) var eventCalendars: [CalendarModel] = []
    @Published private(set) var reminderLists: [CalendarModel] = []
    @Published private(set) var selectedCalendarIDs: Set<String> = []
    @Published private(set) var calendarAuthorizationStatus: EKAuthorizationStatus = .notDetermined
    @Published private(set) var reminderAuthorizationStatus: EKAuthorizationStatus = .notDetermined
    /// Start of the anchored day (name kept for existing callers).
    @Published private(set) var currentWeekStartDate: Date = CalendarManager.startOfDay(Date())
    @Published var mutationError: String?

    private let service = CalendarService()
    private var fetchGeneration = 0
    private var debounceTask: Task<Void, Never>?
    private var observers: [Task<Void, Never>] = []

    private static let storeChangeDelay: Duration = .milliseconds(600)
    /// Accounts push most changes, but some (Exchange, Google) only arrive when asked.
    private static let accountPollInterval: Duration = .seconds(120)
    private var pollTask: Task<Void, Never>?

    private init() {
        observe(.EKEventStoreChanged)
        observe(NSApplication.didBecomeActiveNotification)
        observe(NSWorkspace.didWakeNotification, center: NSWorkspace.shared.notificationCenter)
        scheduleRefresh(after: .zero)
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.accountPollInterval)
                guard let self, !Task.isCancelled else { return }
                // Changes found here arrive as EKEventStoreChanged and refresh through the observer.
                self.service.refreshSources()
            }
        }
    }

    /// Cancels observers and pending work. The shared instance lives for the whole
    /// process, so this exists for completeness and tests.
    func stop() {
        debounceTask?.cancel()
        pollTask?.cancel()
        observers.forEach { $0.cancel() }
        observers.removeAll()
    }

    static func startOfDay(_ date: Date) -> Date {
        Calendar.current.startOfDay(for: date)
    }

    // MARK: Observation

    private func observe(_ name: Notification.Name, center: NotificationCenter = .default) {
        observers.append(Task { [weak self] in
            for await _ in center.notifications(named: name) {
                guard !Task.isCancelled else { return }
                self?.scheduleRefresh(after: Self.storeChangeDelay)
            }
        })
    }

    /// Restarts the countdown so a burst of notifications yields a single refresh.
    private func scheduleRefresh(after delay: Duration) {
        debounceTask?.cancel()
        debounceTask = Task { [weak self] in
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard !Task.isCancelled else { return }
            await self?.refreshPermissionsAndEvents()
        }
    }

    // MARK: Permissions

    func checkCalendarAuthorization() async {
        await check(.event)
    }

    func checkReminderAuthorization() async {
        await check(.reminder)
    }

    private func check(_ entity: EKEntityType) async {
        var status = EKEventStore.authorizationStatus(for: entity)
        setStatus(status, for: entity)
        guard status == .notDetermined else {
            await reloadCalendarAndReminderLists()
            await refreshEvents()
            return
        }
        do {
            let granted = try await service.requestAccess(to: entity)
            status = granted ? .fullAccess : .denied
            setStatus(status, for: entity)
            if status == .fullAccess {
                await reloadCalendarAndReminderLists()
                await refreshEvents()
            }
        } catch {
            setStatus(EKEventStore.authorizationStatus(for: entity), for: entity)
            mutationError = error.localizedDescription
        }
    }

    private func setStatus(_ status: EKAuthorizationStatus, for entity: EKEntityType) {
        if entity == .event {
            if calendarAuthorizationStatus != status { calendarAuthorizationStatus = status }
        } else if reminderAuthorizationStatus != status {
            reminderAuthorizationStatus = status
        }
    }

    private func syncStatuses() {
        setStatus(EKEventStore.authorizationStatus(for: .event), for: .event)
        setStatus(EKEventStore.authorizationStatus(for: .reminder), for: .reminder)
    }

    /// Re-reads access, lists and events without ever prompting.
    func refreshPermissionsAndEvents() async {
        syncStatuses()
        await reloadCalendarAndReminderLists()
        await refreshEvents()
    }

    // MARK: Calendars and selection

    func reloadCalendarAndReminderLists() async {
        syncStatuses()
        let loaded = await service.calendars()
        assign(&allCalendars, loaded)
        assign(&eventCalendars, loaded.filter { !$0.isReminder })
        assign(&reminderLists, loaded.filter(\.isReminder))
        updateSelectedCalendars()
    }

    func updateSelectedCalendars() {
        let known = Set(allCalendars.map(\.id))
        let resolved = Defaults[.calendarSelectionState].resolvedIDs(knownIDs: known)
        if resolved != selectedCalendarIDs { selectedCalendarIDs = resolved }
        fetchGeneration += 1
    }

    func getCalendarSelected(_ calendar: CalendarModel) -> Bool {
        selectedCalendarIDs.contains(calendar.id)
    }

    func setCalendarSelected(_ calendar: CalendarModel, isSelected: Bool) async {
        let known = Set(allCalendars.map(\.id))
        Defaults[.calendarSelectionState] = Defaults[.calendarSelectionState]
            .toggling(calendar.id, on: isSelected, knownIDs: known)
        updateSelectedCalendars()
        await refreshEvents()
    }

    func updateCurrentDate(_ date: Date) async {
        currentWeekStartDate = Self.startOfDay(date)
        await refreshEvents()
    }

    // MARK: Fetching

    private func refreshEvents() async {
        fetchGeneration += 1
        let generation = fetchGeneration
        let calendar = Calendar.current
        let today = Self.startOfDay(Date())
        guard
            let wideStart = calendar.date(byAdding: .day, value: -IntentCalendarMapper.horizonDaysBefore, to: today),
            let wideEnd = calendar.date(byAdding: .day, value: IntentCalendarMapper.horizonDaysAfter + 1, to: today),
            let dayEnd = calendar.date(byAdding: .day, value: 1, to: currentWeekStartDate)
        else { return }
        let dayStart = currentWeekStartDate
        let ids = Array(selectedCalendarIDs)

        let hidden = Set(Defaults[.hiddenCalendarItemIDs])
        let wide = await service.events(from: wideStart, to: wideEnd, calendars: ids).filter { !hidden.contains($0.id) }
        // The day window usually sits inside the wide one; only fetch again when it does not.
        let day: [EventModel]
        if dayStart >= wideStart && dayEnd <= wideEnd {
            day = wide.filter { item in
                item.type.isReminder
                    ? item.start >= dayStart && item.start < dayEnd
                    : item.start < dayEnd && item.end > dayStart
            }
        } else {
            guard generation == fetchGeneration else { return }
            day = await service.events(from: dayStart, to: dayEnd, calendars: ids).filter { !hidden.contains($0.id) }
        }
        guard generation == fetchGeneration else { return }
        assign(&events, day)
        assign(&intentEvents, wide)
    }

    private func assign<T: Equatable>(_ property: inout T, _ value: T) {
        if property != value { property = value }
    }

    // MARK: Writes

    @discardableResult
    func createEvent(title: String, start: Date, end: Date, notes: String? = nil,
                     location: String? = nil, preferHolidayCalendar: Bool = false) async throws -> String {
        let id = try await service.createEvent(
            title: title, start: start, end: end, notes: notes, location: location,
            calendarID: nil, preferHolidayCalendar: preferHolidayCalendar)
        await refreshEvents()
        return id
    }

    func updateEvent(id: String, title: String, start: Date, end: Date,
                     notes: String? = nil, location: String? = nil) async throws {
        try await service.updateEvent(id: id, title: title, start: start, end: end, notes: notes, location: location)
        await refreshEvents()
    }

    /// Own events are deleted from the calendar itself. Someone else's meeting is hidden in Dynamac only,
    /// since deleting it here would not tell the organiser. Returns true when it was hidden.
    @discardableResult
    func deleteCalendarItem(id: String, wholeSeries: Bool = false) async throws -> Bool {
        let known = (intentEvents + events).first { $0.id == id }
        if known?.isInvitation == true {
            hide(id)
            return true
        }
        do {
            try await service.removeCalendarItem(id: id, wholeSeries: wholeSeries)
        } catch CalendarWriteError.readOnly {
            hide(id)
            return true
        }
        await refreshEvents()
        return false
    }

    private func hide(_ id: String) {
        // Ids carry the occurrence date; keep the list short by dropping the oldest.
        var list = Defaults[.hiddenCalendarItemIDs].filter { $0 != id }
        list.append(id)
        Defaults[.hiddenCalendarItemIDs] = Array(list.suffix(300))
        intentEvents.removeAll { $0.id == id }
        events.removeAll { $0.id == id }
    }

    func setReminderCompleted(reminderID: String, completed: Bool) async throws {
        try await service.setReminderCompleted(reminderID: reminderID, completed: completed)
        await refreshEvents()
    }

    func updateReminder(id: String, title: String, dueDate: Date, allDay: Bool,
                        notes: String?, completed: Bool) async throws {
        try await service.updateReminder(id: id, title: title, dueDate: dueDate, allDay: allDay,
                                         notes: notes, completed: completed)
        await refreshEvents()
    }
}
