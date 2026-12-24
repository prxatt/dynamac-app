//
//  IntentPlanBoard.swift
//  Intent tab state — synced with EventKit + PlanTodoStore.
//

import Combine
import AppKit
import Defaults
import Foundation
import SwiftUI

@MainActor
final class IntentPlanBoard: ObservableObject {
    static let shared = IntentPlanBoard()

    private static let breakSeconds = 5 * 60
    private static let defaultFocusMinutes = 25
    private static let minFocusMinutes = 5
    /// Hard cap — grid shrinks to fit; never grow the notch window.
    private static let maxFocusMinutes = 4 * 60

    @Published var mode: IntentPlanMode = .today
    @Published var showCompleted = false
    /// Today shows the hourly forecast in place of plans while this is on. Display only.
    @Published var showWeather = false
    @Published private(set) var todos: [IntentTodoItem] = []
    @Published private(set) var events: [IntentScheduledEvent] = []
    @Published private(set) var calendarDays: [IntentDayBand] = []
    @Published var customCategories: [String: IntentCustomCategory] = [:]
    @Published var selectedDayKey: String = IntentTime.dayKey()
    @Published var itemSheet: IntentItemSheetState?

    @Published private(set) var focusPhase: IntentFocusPhase = .idle
    @Published var focusExpanded = false
    @Published private(set) var focusVisualSeed = Int.random(in: 0..<4)
    @Published private(set) var focusVisualEpoch = Date()
    /// Chosen focus length (minutes). Default 25; work session always uses this, then auto 5-min break.
    @Published private(set) var configuredFocusMinutes = defaultFocusMinutes
    @Published private(set) var linkedItem: IntentFocusableItem?
    @Published private(set) var secondsLeft = defaultFocusMinutes * 60
    @Published private(set) var breakSecondsLeft = breakSeconds
    @Published private(set) var totalSeconds = defaultFocusMinutes * 60
    /// Short-lived cue so a collapsed notch can celebrate a break, a resume or a finished session.
    @Published private(set) var focusCue: IntentFocusCue?
    /// A focus tied to a meeting runs straight through. Breaks belong to personal work only.
    @Published private(set) var focusIsMeetingBound = false
    /// The user's own focus length, put back after a meeting-length session.
    private var minutesBeforeMeeting: Int?
    private var cueTask: Task<Void, Never>?

    private var tickTimer: AnyCancellable?
    private var focusClock: FocusCountdown?
    private var calendarCancellable: AnyCancellable?
    private var todoCancellable: AnyCancellable?
    private var displayPrefsCancellable: AnyCancellable?
    private var wakeCancellable: AnyCancellable?
    private var lastEventModels: [EventModel] = []
    private var pendingReminderIDs: Set<String> = []

    private var dayChangeCancellable: AnyCancellable?
    private var lastTodayKey = IntentTime.dayKey()

    private init() {
        wakeCancellable = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.tickFocus(); self?.refreshDay() }
        // The panel outlives midnight: Today must follow the clock, not the day the app launched.
        dayChangeCancellable = NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshDay() }
        calendarDays = [IntentCalendarMapper.emptyTodayBand()]
        selectedDayKey = todayBand.key
        customCategories = IntentCustomCategoryStore.load()

        calendarCancellable = CalendarManager.shared.$intentEvents
            .receive(on: RunLoop.main)
            .sink { [weak self] models in
                self?.rebuildFromCalendar(models)
            }

        todoCancellable = PlanTodoStore.shared.$items
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.rebuildFromCalendar(self.lastEventModels)
            }

        displayPrefsCancellable = Defaults.publisher(keys: .hideHolidays, .hideAllDayEvents, .hideCompletedReminders)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.rebuildFromCalendar(self.lastEventModels)
            }
    }

    var focusActive: Bool { focusPhase != .idle }

    /// Grid resolution for the current focus length.
    /// ≤2 min → one cell per second; otherwise one cell per minute (shrinks up to 4h).
    var focusGridCellCount: Int {
        switch focusPhase {
        case .break:
            return max(1, Self.breakSeconds / 60) // 5 minute cells
        case .work, .idle:
            let minutes = max(1, configuredFocusMinutes)
            if minutes <= 2 {
                return minutes * 60
            }
            return minutes
        }
    }

    var focusGridUsesSeconds: Bool {
        focusPhase != .break && configuredFocusMinutes <= 2
    }

    var focusDurationStepMinutes: Int { FocusDurationControl.step }

    var progress: Double {
        totalSeconds > 0 ? 1 - Double(secondsLeft) / Double(totalSeconds) : 0
    }

    var breakProgress: Double {
        Self.breakSeconds > 0 ? 1 - Double(breakSecondsLeft) / Double(Self.breakSeconds) : 0
    }

    /// A meeting under way today. Reads today's band, not the day shown in the Intent tab: browsing tomorrow
    /// must not hide the meeting that is happening now.
    var liveEvent: IntentScheduledEvent? {
        let now = IntentTime.agendaNowMinutes()
        return todayBand.events.filter { !$0.isDayObservance && IntentTime.isEventLive($0, nowMinutes: now) }
            .max { $0.startMinutes < $1.startMinutes }
    }

    /// The next timed meeting today when it starts within `minutes`.
    func upcomingEvent(within minutes: Int = ClosedStatusPolicy.eventLeadMinutes) -> IntentScheduledEvent? {
        let now = IntentTime.agendaNowMinutes()
        return todayBand.events
            .filter { !$0.isDayObservance && !$0.isAllDay && !$0.isCivilAllDay && $0.startMinutes > now && $0.startMinutes - now <= minutes }
            .min { $0.startMinutes < $1.startMinutes }
    }

    var focusableLabel: String {
        linkedItem?.title ?? "Focus"
    }

    var focusableCategory: IntentTaskCategory {
        linkedItem?.category ?? .work
    }

    var linkedFocusId: String? {
        linkedItem?.id
    }

    var todayBand: IntentDayBand {
        calendarDays.first(where: \.isToday) ?? IntentCalendarMapper.emptyTodayBand()
    }

    var selectedBand: IntentDayBand {
        calendarDays.first(where: { $0.key == selectedDayKey }) ?? todayBand
    }

    /// Rebuild the day bands for the current date and move Today forward if it was the selected day.
    func refreshDay() {
        rebuildFromCalendar(lastEventModels)
        syncToToday()
    }

    /// Opening the panel on an old day is never what anyone wants.
    func syncToToday() {
        let today = IntentTime.dayKey()
        if selectedDayKey < today, calendarDays.contains(where: { $0.key == today }) { selectedDayKey = today }
    }

    func setSelectedDayKey(_ key: String) {
        selectedDayKey = key
    }

    var listMinimal: Bool {
        focusPhase == .work && focusExpanded
    }

    var openTodos: [IntentTodoItem] {
        todos.filter { !$0.done && $0.timeLabel == nil }
    }

    var timedOpenTodos: [IntentTodoItem] {
        todos.filter { !$0.done && $0.timeLabel != nil }
    }

    var completedTodos: [IntentTodoItem] {
        todos.filter(\.done)
    }

    var pastEvents: [IntentScheduledEvent] {
        let now = IntentTime.agendaNowMinutes()
        return events.filter { IntentTime.isEventPast($0, nowMinutes: now) }
    }

    func refresh() async {
        await CalendarManager.shared.checkCalendarAuthorization()
        await CalendarManager.shared.checkReminderAuthorization()
        await CalendarManager.shared.updateCurrentDate(Date())
    }

    // MARK: - Mode / sheet

    func setMode(_ next: IntentPlanMode) {
        mode = next
        showCompleted = false
        itemSheet = nil
    }

    func toggleCompletedView() {
        showCompleted.toggle()
        if showCompleted { itemSheet = nil }
    }

    func openAddSheet() {
        showCompleted = false
        itemSheet = .add(dayKey: selectedDayKey)
    }

    func openTodoSheet(_ id: String) {
        itemSheet = .todo(id: id)
    }

    func openEventSheet(_ id: String, dayKey: String? = nil) {
        itemSheet = .event(id: id, dayKey: dayKey ?? todayBand.key)
    }

    func closeItemSheet() {
        itemSheet = nil
    }

    func jumpToIntent() {
        DynamacViewCoordinator.shared.currentView = .intent
    }

    // MARK: - Todos

    func toggleTodo(_ id: String) {
        let planItems = PlanTodoStore.shared.items
        if IntentCalendarMapper.isLocalTodo(id: id, planItems: planItems), let uuid = UUID(uuidString: id) {
            PlanTodoStore.shared.toggle(uuid)
            CalendarManager.shared.mutationError = PlanTodoStore.shared.writeError
            return
        }
        guard !pendingReminderIDs.contains(id), let item = todos.first(where: { $0.id == id }) else { return }
        pendingReminderIDs.insert(id)
        Task {
            defer { pendingReminderIDs.remove(id) }
            do { try await CalendarManager.shared.setReminderCompleted(reminderID: id, completed: !item.done) }
            catch { CalendarManager.shared.mutationError = error.localizedDescription }
        }
    }

    func addTodo(title: String, category: IntentTaskCategory, timeLabel: String?, dayKey: String) {
        _ = PlanTodoStore.shared.add(
            title,
            category: category.rawValue,
            timeLabel: timeLabel,
            dayKey: dayKey
        )
    }

    func updateTodo(id: String, title: String, category: IntentTaskCategory, timeLabel: String?, completed: Bool) async throws {
        let planItems = PlanTodoStore.shared.items
        if IntentCalendarMapper.isLocalTodo(id: id, planItems: planItems), let uuid = UUID(uuidString: id) {
            PlanTodoStore.shared.update(
                id: uuid,
                title: title,
                category: category.rawValue,
                timeLabel: timeLabel,
                isDone: completed
            )
            try checkLocalWrite()
            return
        }
        guard let todo = todos.first(where: { $0.id == id }) else { throw CalendarWriteError.itemMissing }
        let dayKey = todo.dayKey ?? todayBand.key
        guard let day = IntentCalendarMapper.date(fromDayKey: dayKey) else { throw CalendarWriteError.itemMissing }
        let allDay = timeLabel == nil
        let dueDate: Date
        if let timeLabel, let mins = IntentTime.labelToMinutes(timeLabel) {
            dueDate = IntentCalendarMapper.date(on: day, minutes: mins)
        } else {
            dueDate = day
        }
        let existing = CalendarManager.shared.intentEvents.first(where: { $0.id == id })?.notes
        let notes = IntentEventMetadata.notes(for: category, existingNotes: existing)
        try await CalendarManager.shared.updateReminder(
                id: id,
                title: title,
                dueDate: dueDate,
                allDay: allDay,
                notes: notes,
                completed: completed
        )
    }

    private func checkLocalWrite() throws {
        if let message = PlanTodoStore.shared.writeError {
            throw NSError(domain: "DynaMac.Tasks", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
        }
    }

    func deleteTodo(_ id: String) async throws {
        let planItems = PlanTodoStore.shared.items
        if IntentCalendarMapper.isLocalTodo(id: id, planItems: planItems), let uuid = UUID(uuidString: id) {
            PlanTodoStore.shared.remove(uuid)
            try checkLocalWrite()
            return
        }
        try await CalendarManager.shared.deleteCalendarItem(id: id)
    }

    // MARK: - Events

    func addEvent(
        title: String,
        category: IntentTaskCategory,
        durationMinutes: Int,
        startMinutes: Int? = nil,
        location: String = "",
        dayKey: String?
    ) async throws {
        let duration = max(15, durationMinutes)
        let targetKey = dayKey ?? selectedDayKey
        guard let day = IntentCalendarMapper.date(fromDayKey: targetKey) else {
            throw NSError(domain: "DynaMac.Planning", code: 1, userInfo: [NSLocalizedDescriptionKey: "Selected date is unavailable. Choose another day and retry."])
        }
        let startMin = startMinutes ?? IntentTime.defaultEventStartMinutes()
        let start = IntentCalendarMapper.date(on: day, minutes: IntentTime.clampMinutes(startMin))
        let end = Calendar.current.date(byAdding: .minute, value: duration, to: start) ?? start

        let notes = IntentEventMetadata.notes(for: category)
        let preferHoliday = category.builtIn == .holiday
        _ = try await CalendarManager.shared.createEvent(
                title: title,
                start: start,
                end: end,
                notes: notes,
                location: location.trimmingCharacters(in: .whitespacesAndNewlines),
                preferHolidayCalendar: preferHoliday
        )
    }

    func updateEvent(
        dayKey: String,
        id: String,
        title: String,
        category: IntentTaskCategory,
        durationMinutes: Int,
        startMinutes: Int,
        location: String = ""
    ) async throws {
        guard let day = IntentCalendarMapper.date(fromDayKey: dayKey) else {
            throw NSError(domain: "DynaMac.Planning", code: 1, userInfo: [NSLocalizedDescriptionKey: "Selected date is unavailable. Choose another day and retry."])
        }
        let start = IntentCalendarMapper.date(on: day, minutes: IntentTime.clampMinutes(startMinutes))
        let end = Calendar.current.date(byAdding: .minute, value: max(15, durationMinutes), to: start) ?? start
        let existing = CalendarManager.shared.intentEvents.first(where: { $0.id == id })?.notes
        let notes = IntentEventMetadata.notes(for: category, existingNotes: existing)
        try await CalendarManager.shared.updateEvent(id: id, title: title, start: start, end: end, notes: notes, location: location.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    func deleteEvent(dayKey: String, id: String, wholeSeries: Bool = false) async throws {
        _ = dayKey
        try await CalendarManager.shared.deleteCalendarItem(id: id, wholeSeries: wholeSeries)
    }

    // MARK: - Custom categories

    @discardableResult
    func addCustomCategory(_ label: String, color: String? = nil) -> String {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let id = IntentCategoryResolver.customCategoryId(label: trimmed)
        guard customCategories[id] == nil else { return id }
        let palette = IntentCategoryResolver.customPalette
        let colorHex = color ?? palette[customCategories.count % palette.count]
        customCategories[id] = IntentCustomCategory(id: id, label: trimmed, colorHex: colorHex)
        IntentCustomCategoryStore.save(customCategories)
        return id
    }

    // MARK: - Focus

    func toggleFocusExpanded() {
        focusExpanded.toggle()
    }

    func adjustFocusMinutes(_ delta: Int) { setFocusMinutes(configuredFocusMinutes + delta) }

    /// "Focus until my next event": the duration ends before the meeting, with no breaks.
    func setFocusUntilEvent(minutes: Int) {
        guard focusPhase == .idle else { return }
        focusIsMeetingBound = true
        applyFocusMinutes(minutes)
    }

    func setFocusMinutes(_ minutes: Int) {
        guard focusPhase == .idle else { return }
        focusIsMeetingBound = false
        applyFocusMinutes(minutes)
    }

    private func applyFocusMinutes(_ minutes: Int) {
        let next = FocusDurationControl.clamped(minutes)
        guard next != configuredFocusMinutes else { return }
        configuredFocusMinutes = next
        totalSeconds = next * 60
        secondsLeft = totalSeconds
    }

    func startFocus(item: IntentFocusableItem?) {
        // Replacing a running session: drop its meeting length and no-breaks rule first.
        if focusPhase != .idle { resetFocusState() }
        let target = item ?? liveEvent.map { IntentFocusableItem.event($0) }
        // Focusing on a meeting lasts exactly as long as what is left of it; otherwise the chosen block.
        var duration = configuredFocusMinutes * 60
        if case .event(let event) = target, let seconds = MeetingFocus.seconds(startMinutes: event.startMinutes, endMinutes: event.endMinutes,
                                                                                      allDay: event.isAllDay || event.isCivilAllDay) {
            minutesBeforeMeeting = minutesBeforeMeeting ?? configuredFocusMinutes
            duration = seconds
            configuredFocusMinutes = max(1, Int(ceil(Double(seconds) / 60)))
        }
        linkedItem = target
        totalSeconds = duration
        secondsLeft = duration
        var meeting = focusIsMeetingBound
        if case .event = target { meeting = true }
        focusIsMeetingBound = meeting
        focusClock = meeting
            ? FocusCountdown(workSeconds: duration)
            : FocusCountdown(workSeconds: duration, breakSeconds: Self.breakSeconds, workIntervalSeconds: 25 * 60)
        focusVisualSeed = (focusVisualSeed + Int.random(in: 1...3)) % 4
        focusVisualEpoch = Date()
        focusPhase = .work
        focusExpanded = false
        breakSecondsLeft = Self.breakSeconds
        clearCue()

        WorkoutSessionManager.shared.start(minutes: max(1, configuredFocusMinutes))
        startTickTimer()
    }

    func startFocus(on event: IntentScheduledEvent) {
        startFocus(item: .event(event))
    }

    func endFocus(completeTodo: Bool) {
        if completeTodo, case .todo(let todo) = linkedItem {
            toggleTodo(todo.id)
        }
        resetFocusState()
    }

    func skipBreak() {
        focusClock?.skipCurrentBreak()
        tickFocus()
    }

    private func postCue(_ kind: IntentFocusCue.Kind) {
        focusCue = IntentFocusCue(kind: kind, at: Date(), minutes: configuredFocusMinutes)
        if Defaults[.enableHaptics] {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
        cueTask?.cancel()
        cueTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            self?.focusCue = nil
        }
    }

    private func clearCue() {
        cueTask?.cancel()
        cueTask = nil
        focusCue = nil
    }

    private func resetFocusState() {
        focusIsMeetingBound = false
        focusClock = nil
        focusPhase = .idle
        focusExpanded = false
        linkedItem = nil
        if let restored = minutesBeforeMeeting {
            configuredFocusMinutes = restored
            minutesBeforeMeeting = nil
        }
        let secs = configuredFocusMinutes * 60
        secondsLeft = secs
        totalSeconds = secs
        breakSecondsLeft = Self.breakSeconds
        stopTickTimer()
        WorkoutSessionManager.shared.stop()
    }

    private func startTickTimer() {
        stopTickTimer()
        tickTimer = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.tickFocus() }
    }

    private func stopTickTimer() {
        tickTimer?.cancel()
        tickTimer = nil
    }

    private func tickFocus() {
        guard focusPhase != .idle, let focusClock else {
            stopTickTimer()
            return
        }
        let snapshot = focusClock.snapshot()
        switch snapshot.phase {
        case .work:
            if focusPhase != .work {
                focusPhase = .work
                focusVisualEpoch = Date()
                postCue(.focusResumed)
                WorkoutSessionManager.shared.start(minutes: max(1, Int(ceil(Double(snapshot.secondsRemaining) / 60))))
            }
            secondsLeft = snapshot.secondsRemaining
        case .breakTime:
            secondsLeft = snapshot.workSecondsRemaining ?? 0
            breakSecondsLeft = snapshot.secondsRemaining
            if focusPhase != .break {
                focusPhase = .break
                focusVisualEpoch = Date()
                postCue(.breakStarted)
                WorkoutSessionManager.shared.stop()
            }
        case .finished:
            resetFocusState()
            postCue(.finished)
        }
    }

    // MARK: - Calendar sync

    private func rebuildFromCalendar(_ models: [EventModel]) {
        lastEventModels = models
        customCategories = IntentCustomCategoryStore.load().merging(IntentCalendarMapper.sourceCategories(models)) { _, source in source }
        calendarDays = IntentCalendarMapper.buildDayBands(from: models)
        let todayNow = IntentTime.dayKey()
        if selectedDayKey == lastTodayKey, todayNow != lastTodayKey, calendarDays.contains(where: { $0.key == todayNow }) {
            selectedDayKey = todayNow
        }
        lastTodayKey = todayNow
        if calendarDays.contains(where: { $0.key == selectedDayKey }) == false {
            selectedDayKey = todayBand.key
        }
        events = selectedBand.events
        todos = IntentCalendarMapper.buildTodos(
            from: models,
            planItems: PlanTodoStore.shared.items
        )
    }
}
