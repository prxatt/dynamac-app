//
//  IntentItemSheet.swift
//  Inline add/view/edit — parity with dynamac-web ItemSheet.tsx
//

import SwiftUI

private enum SheetMode {
    case add, view, edit
}

private enum AddKind: Hashable {
    case task, event
}

struct IntentItemSheet: View {
    let sheet: IntentItemSheetState
    let onClose: () -> Void
    var panelTint: Color?

    @ObservedObject private var board = IntentPlanBoard.shared

    var body: some View {
        IntentItemSheetBody(sheet: sheet, onClose: onClose, panelTint: panelTint)
    }
}

private struct IntentItemSheetBody: View {
    let sheet: IntentItemSheetState
    let onClose: () -> Void
    var panelTint: Color?

    @ObservedObject private var board = IntentPlanBoard.shared

    @State private var mode: SheetMode
    @State private var addKind: AddKind = .task
    @State private var title: String
    @State private var location: String
    @State private var category: IntentTaskCategory
    @State private var categoryTouched: Bool
    @State private var taskTimeMinutes: Int?
    @State private var status: IntentTaskStatus
    @State private var startMinutes: Int
    @State private var durationMinutes: Int
    /// The day a new item lands on. Shown in the header and steppable, so the date is never a surprise.
    @State private var addDay: String
    @State private var confirmingDelete = false
    /// A repeating event asks whether to remove this occurrence or the whole series.
    @State private var askingSeries = false
    private enum OpenPicker { case category, time, duration, date }
    @State private var openPicker: OpenPicker?
    private func isOpen(_ picker: OpenPicker) -> Binding<Bool> {
        Binding(get: { openPicker == picker }, set: { openPicker = $0 ? picker : nil })
    }
    @State private var isSaving = false
    @State private var saveError: String?
    @FocusState private var titleFocused: Bool
    @FocusState private var locationFocused: Bool

    private var isAdd: Bool {
        if case .add = sheet { return true }
        return false
    }
    private var addDayKey: String? {
        if case .add(let dayKey) = sheet { return dayKey }
        return nil
    }

    private var todo: IntentTodoItem? {
        if case .todo(let id) = sheet { return board.todos.first { $0.id == id } }
        return nil
    }

    private var eventEntry: (event: IntentScheduledEvent, dayKey: String)? {
        if case .event(let id, let dayKey) = sheet {
            if let key = dayKey,
               let day = board.calendarDays.first(where: { $0.key == key }),
               let event = day.events.first(where: { $0.id == id }) {
                return (event, key)
            }
            for day in board.calendarDays {
                if let event = day.events.first(where: { $0.id == id }) {
                    return (event, day.key)
                }
            }
        }
        return nil
    }

    init(sheet: IntentItemSheetState, onClose: @escaping () -> Void, panelTint: Color?) {
        self.sheet = sheet
        self.onClose = onClose
        self.panelTint = panelTint

        let board = IntentPlanBoard.shared
        let isAdd: Bool
        if case .add = sheet {
            isAdd = true
        } else {
            isAdd = false
        }
        let todo: IntentTodoItem? = {
            if case .todo(let id) = sheet { return board.todos.first { $0.id == id } }
            return nil
        }()
        let event: IntentScheduledEvent? = {
            if case .event(let id, let dayKey) = sheet {
                if let key = dayKey,
                   let day = board.calendarDays.first(where: { $0.key == key }) {
                    return day.events.first { $0.id == id }
                }
                return board.calendarDays.flatMap(\.events).first { $0.id == id }
            }
            return nil
        }()

        let initialAddDay: String = { if case .add(let key) = sheet { return key ?? board.selectedDayKey }; return board.selectedDayKey }()
        _addDay = State(initialValue: initialAddDay)
        _mode = State(initialValue: isAdd ? .add : .edit)
        _title = State(initialValue: todo?.title ?? event?.title ?? "")
        _location = State(initialValue: event.flatMap { event in CalendarManager.shared.intentEvents.first { $0.id == event.id }?.location } ?? "")
        _category = State(initialValue: todo?.category ?? event?.category ?? .work)
        _categoryTouched = State(initialValue: !isAdd)
        _taskTimeMinutes = State(initialValue: IntentTime.labelToMinutes(todo?.timeLabel ?? ""))
        _status = State(initialValue: (todo?.done == true) ? .done : .open)
        _startMinutes = State(initialValue: event?.startMinutes ?? IntentTime.defaultEventStartMinutes())
        _durationMinutes = State(initialValue: event.map { IntentTime.eventDurationMinutes($0) } ?? 60)
    }

    private var itemKind: AddKind {
        if isAdd { return addKind }
        if todo != nil { return .task }
        return .event
    }

    private var isTodoItem: Bool { itemKind == .task }
    private var editing: Bool { mode == .add || mode == .edit }

    private var headerBand: IntentDayBand {
        if isAdd, let day = board.calendarDays.first(where: { $0.key == addDay }) {
            return day
        }
        if let entry = eventEntry, let day = board.calendarDays.first(where: { $0.key == entry.dayKey }) {
            return day
        }
        if let todo, let key = todo.dayKey,
           let day = board.calendarDays.first(where: { $0.key == key }) {
            return day
        }
        return board.todayBand
    }

    private var surface: Color {
        panelTint ?? IntentPalette.todayFill
    }

    private var ink: Color { IntentPalette.ink }

    private var showStatusField: Bool {
        isTodoItem && (mode == .view || mode == .edit)
    }

    private var taskTimeLabel: String {
        taskTimeMinutes.map { IntentTime.minutesToLabel($0) } ?? ""
    }

    private var thirdFieldLabel: String {
        if itemKind == .event { return editing ? "Duration" : "Ends" }
        if isTodoItem {
            if showStatusField { return "Status" }
            if taskTimeMinutes != nil { return "Scheduled" }
            return "When"
        }
        return "When"
    }

    var body: some View {
        if !isAdd && todo == nil && eventEntry == nil {
            EmptyView()
        } else {
            content
        }
    }

    private var sheetStack: some View {
        VStack(alignment: .leading, spacing: 4) {
            headerRow

            if editing {
                TextField("", text: $title, prompt: NotchInput.prompt(isTodoItem ? "What needs doing?" : "Event name"))
                    .focused($titleFocused)
                    .accessibilityLabel(isTodoItem ? "Task title" : "Event title")
                    .font(.system(size: 17, weight: .semibold))
                    .notchInputField(focused: titleFocused, verticalPadding: 3)
                    .onChange(of: title) { _, newValue in
                        if mode == .add && !categoryTouched {
                            category = IntentCategoryResolver.resolveCategory(hint: newValue)
                        }
                    }
                    .onSubmit { if !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { handleSave() } }
            }

            HStack(spacing: 8) {
                IntentMetaField(label: "Category", ink: ink, isAdd: isAdd) {
                    if editing {
                        IntentCategoryPicker(
                            value: $category,
                            customCategories: board.customCategories,
                            ink: ink,
                            isOpen: isOpen(.category)
                        )
                        .onChange(of: category) { _, _ in
                            categoryTouched = true
                        }
                    } else {
                        Text(IntentPalette.categoryLabel(category, custom: board.customCategories))
                    }
                }

                IntentMetaField(label: itemKind == .event ? "Start" : "Time", ink: ink, isAdd: isAdd) {
                    if itemKind == .event {
                        if editing {
                            IntentTimeSlider(
                                valueMinutes: Binding(
                                    get: { startMinutes },
                                    set: { startMinutes = $0 ?? IntentTime.defaultEventStartMinutes() }
                                ),
                                ink: ink,
                                label: "Start time",
                                isOpen: isOpen(.time)
                            )
                        } else if let event = eventEntry?.event {
                            Text(IntentTime.minutesToLabel(event.startMinutes))
                        } else {
                            Text("—")
                        }
                    } else if editing {
                        IntentTimeSlider(valueMinutes: $taskTimeMinutes, ink: ink, isOpen: isOpen(.time))
                    } else {
                        Text(taskTimeMinutes == nil ? "Anytime" : taskTimeLabel)
                    }
                }

                if itemKind == .event || showStatusField {
                IntentMetaField(label: thirdFieldLabel, ink: ink, isAdd: isAdd) {
                    if itemKind == .event {
                        if editing {
                            IntentDurationPicker(valueMinutes: $durationMinutes, ink: ink, isOpen: isOpen(.duration))
                        } else if let event = eventEntry?.event {
                            Text(IntentTime.minutesToLabel(event.endMinutes))
                        } else {
                            Text("—")
                        }
                    } else if showStatusField && editing {
                        IntentStatusPicker(
                            value: $status,
                            ink: ink,
                            isAdd: isAdd,
                            disabled: false
                        )
                    } else if showStatusField && !editing {
                        Text(todo?.done == true ? "Done" : "Open")
                    } else {
                        Text(taskTimeMinutes == nil ? (mode == .add ? "Flexible" : "Anytime") : taskTimeLabel)
                    }
                }
                }
            }
            .disabled(isSaving)
            if editing, let picker = openPicker {
                Group {
                    switch picker {
                    case .category:
                        IntentCategoryPanel(
                            value: $category, customCategories: board.customCategories,
                            onCreateCategory: { label, color in
                                categoryTouched = true
                                return board.addCustomCategory(label, color: color)
                            },
                            ink: ink, isOpen: isOpen(.category))
                    case .time:
                        IntentTimePanel(
                            valueMinutes: itemKind == .event
                                ? Binding(get: { startMinutes }, set: { startMinutes = $0 ?? IntentTime.defaultEventStartMinutes() })
                                : $taskTimeMinutes,
                            ink: ink, allowClear: itemKind != .event,
                            label: itemKind == .event ? "Start time" : "Time", isOpen: isOpen(.time))
                    case .duration:
                        IntentDurationPanel(valueMinutes: $durationMinutes, ink: ink, isOpen: isOpen(.duration))
                    case .date:
                        IntentDatePanel(dayKey: $addDay, ink: ink, isOpen: isOpen(.date))
                    }
                }
                .transition(.opacity.combined(with: .offset(y: -4)))
            }
            if itemKind == .event {
                if editing {
                    HStack(spacing: 7) {
                        Image(systemName: "mappin.and.ellipse").accessibilityHidden(true).foregroundStyle(NotchInput.placeholder)
                        TextField("", text: $location, prompt: NotchInput.prompt("Location or meeting link"))
                            .textFieldStyle(.plain).accessibilityLabel("Event location")
                            .focused($locationFocused)
                    }
                    .font(.system(size: 12))
                    .notchInputField(focused: locationFocused, verticalPadding: 5)
                } else if !location.isEmpty {
                    // Read-only: plain text on the card, never a field that looks typeable.
                    Label(location, systemImage: "mappin.and.ellipse")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(ink).lineLimit(1)
                        .padding(.horizontal, 2)
                }
            }
            Spacer(minLength: 0)
            if let saveError {
                Text(saveError).font(.system(size: 11, weight: .medium))
                    .foregroundStyle(ink).fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Could not save: \(saveError)")
            }
            footerRow.disabled(isSaving)
        }
    }

    /// The form scrolls only when it must, so an error line or a long location can never push the buttons out of view.
    private var content: some View {
        GeometryReader { geo in
            ScrollView(.vertical, showsIndicators: false) {
                sheetStack.frame(minHeight: max(0, geo.size.height - 16)).padding(8)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .modifier(IntentColoredSurface(fill: surface))
        .foregroundStyle(ink)
        .transition(.opacity.combined(with: .offset(y: 4)))
        .task {
            // Request focus after the newly inserted field enters the responder tree.
            await Task.yield()
            titleFocused = editing
        }
        .onChange(of: editing) { _, value in titleFocused = value }
        .onExitCommand {
            guard !isSaving else { return }
            onClose()
        }
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            Image(systemName: isTodoItem ? "circle" : "calendar").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
            Text(headerTitle).font(.system(size: 14, weight: .bold)).lineLimit(1).accessibilityAddTraits(.isHeader)
            if isAdd { addKindToggle }
            Spacer(minLength: 4)
            if isAdd { dayStepButton("chevron.left", label: "Previous day", delta: -1) }
            if isAdd {
                // The date opens a month to pick from; the arrows beside it still step one day.
                Button { withAnimation(.smooth(duration: 0.2)) { openPicker = openPicker == .date ? nil : .date } } label: {
                    HStack(spacing: 3) {
                        Text(addDayLabel).font(.system(size: 10, weight: .bold)).monospacedDigit()
                        Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold))
                            .rotationEffect(.degrees(openPicker == .date ? 180 : 0))
                    }
                    .padding(.horizontal, 8).frame(height: 22)
                    .background(Capsule().fill(Color.black.opacity(openPicker == .date ? 0.2 : 0.1)))
                }
                .buttonStyle(.plain).foregroundStyle(ink).disabled(isSaving)
                .accessibilityLabel("Date, \(addDayLabel). Opens a calendar.")
            } else {
                Text("\(headerBand.date) \(headerBand.monthLabel)")
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(ink.opacity(0.85)).monospacedDigit()
                    .accessibilityLabel("Date \(headerBand.dayLabel) \(headerBand.date) \(headerBand.monthLabel)")
            }
            if isAdd { dayStepButton("chevron.right", label: "Next day", delta: 1) }
            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: 10, weight: .semibold))
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.black.opacity(0.1)))
            }
            .buttonStyle(.plain).accessibilityLabel("Close").disabled(isSaving)
            .keyboardShortcut(.cancelAction)
        }
    }

    /// "3 NOV", or with the year when it is not this year. Built from the chosen day itself, so any date can show.
    private var addDayLabel: String {
        guard let date = IntentCalendarMapper.date(fromDayKey: addDay) else { return "Today" }
        let sameYear = Calendar.current.isDate(date, equalTo: Date(), toGranularity: .year)
        return (sameYear ? date.formatted(.dateTime.day().month(.abbreviated))
                         : date.formatted(.dateTime.day().month(.abbreviated).year())).uppercased()
    }

    private func dayStepButton(_ symbol: String, label: String, delta: Int) -> some View {
        return Button {
            if let date = IntentCalendarMapper.date(fromDayKey: addDay),
               let next = Calendar.current.date(byAdding: .day, value: delta, to: date) {
                addDay = IntentCalendarMapper.dayKey(for: next)
            }
        } label: {
            Image(systemName: symbol).font(.system(size: 9, weight: .bold)).frame(width: 20, height: 22)
                .background(Circle().fill(Color.black.opacity(0.08)))
        }
        .buttonStyle(.plain).disabled(isSaving)
        .accessibilityLabel(label)
    }

    private var headerTitle: String {
        if editing {
            if isTodoItem {
                return mode == .add ? "New task" : "Edit task"
            }
            return mode == .add ? "New event" : "Edit event"
        }
        return todo?.title ?? eventEntry?.event.title ?? ""
    }

    private var addKindToggle: some View {
        HStack(spacing: 4) {
            ForEach([AddKind.task, .event], id: \.self) { kind in
                Button(kind == .task ? "To-do" : "Event") {
                    addKind = kind
                }
                .font(.system(size: 10, weight: .semibold))
                .textCase(.none)
                .padding(.horizontal, 12)
                .frame(height: 22)
                .background(
                    Capsule().fill(addKind == kind ? Color.black.opacity(0.88) : Color.black.opacity(0.08))
                )
                .foregroundStyle(addKind == kind ? .white : ink)
                .buttonStyle(.plain)
                .accessibilityAddTraits(addKind == kind ? .isSelected : [])
            }
        }
    }

    private var footerRow: some View {
        HStack(spacing: 8) {
            if !isAdd && askingSeries {
                seriesChoice("This event") { handleDelete(wholeSeries: false) }
                seriesChoice("All events") { handleDelete(wholeSeries: true) }
                seriesChoice("Keep", destructive: false) { askingSeries = false; confirmingDelete = false }
            } else if !isAdd {
                // Deleting can remove a real calendar event, so it takes two deliberate taps.
                Button(confirmingDelete ? "Tap again to delete" : "Delete") {
                    if confirmingDelete, isRepeatingOwnEvent { askingSeries = true } else if confirmingDelete { handleDelete() } else {
                        confirmingDelete = true
                        Task { try? await Task.sleep(for: .seconds(3)); confirmingDelete = false }
                    }
                }
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(confirmingDelete ? .white : ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 8).fill(confirmingDelete ? Color(red: 0.72, green: 0.16, blue: 0.12) : Color.black.opacity(0.12)))
                .buttonStyle(.plain)
                .accessibilityHint("Removes this \(isTodoItem ? "to-do" : "event")")
            } else {
                Button("Cancel", action: onClose)
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.1)))
                    .buttonStyle(.plain)
            }

            if !isAdd && mode == .view && itemKind == .event, let event = eventEntry?.event {
                Button("Focus") {
                    board.startFocus(item: .event(event))
                    onClose()
                }
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.28)))
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)

            if editing {
                Button(isSaving ? "Saving…" : (mode == .add ? (isTodoItem ? "Create task" : "Create event") : "Save"), action: handleSave)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.88)))
                    .buttonStyle(.plain)
            } else {
                Button("Edit") { mode = .edit }
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.55)))
                    .buttonStyle(.plain)
            }
        }
    }

    private func handleSave() {
        guard !isSaving else { return }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = trimmed.isEmpty
            ? (isTodoItem ? "New task" : "New event")
            : trimmed

        if mode == .add {
            let targetDayKey = addDay
            if addKind == .task {
                board.addTodo(
                    title: finalTitle,
                    category: category,
                    timeLabel: taskTimeLabel.isEmpty ? nil : taskTimeLabel,
                    dayKey: targetDayKey
                )
            } else {
                isSaving = true
                saveError = nil
                Task { @MainActor in
                    do {
                        try await board.addEvent(title: finalTitle, category: category,
                            durationMinutes: durationMinutes, startMinutes: startMinutes, location: location, dayKey: targetDayKey)
                        IntentCategoryUsage.record(category.rawValue)
                        isSaving = false
                        onClose()
                    } catch {
                        isSaving = false
                        saveError = error.localizedDescription
                    }
                }
                return
            }
            if let error = PlanTodoStore.shared.writeError { saveError = error; return }
            IntentCategoryUsage.record(category.rawValue)
            onClose()
            return
        }

        if isTodoItem, let todo {
            isSaving = true
            saveError = nil
            Task { @MainActor in
                do {
                    try await board.updateTodo(id: todo.id, title: finalTitle, category: category,
                        timeLabel: taskTimeLabel.isEmpty ? nil : taskTimeLabel, completed: status == .done)
                    IntentCategoryUsage.record(category.rawValue)
                    isSaving = false
                    mode = .view
                } catch {
                    isSaving = false
                    saveError = error.localizedDescription
                }
            }
            return
        }

        if itemKind == .event, let entry = eventEntry {
            isSaving = true
            saveError = nil
            Task { @MainActor in
                do {
                    try await board.updateEvent(dayKey: entry.dayKey, id: entry.event.id,
                        title: finalTitle, category: category, durationMinutes: durationMinutes, startMinutes: startMinutes, location: location)
                    IntentCategoryUsage.record(category.rawValue)
                    isSaving = false
                    mode = .view
                } catch {
                    isSaving = false
                    saveError = error.localizedDescription
                }
            }
        }
    }

    private var isRepeatingOwnEvent: Bool {
        guard itemKind == .event, let id = eventEntry?.event.id,
              let model = CalendarManager.shared.intentEvents.first(where: { $0.id == id }) else { return false }
        return model.hasRecurrenceRules && !model.isInvitation
    }

    private func seriesChoice(_ label: String, destructive: Bool = true, action: @escaping () -> Void) -> some View {
        Button(label, action: action)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(destructive ? .white : ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 8).fill(destructive ? Color(red: 0.72, green: 0.16, blue: 0.12) : Color.black.opacity(0.12)))
            .buttonStyle(.plain)
            .disabled(isSaving)
    }

    private func handleDelete(wholeSeries: Bool = false) {
        guard !isSaving else { return }
        isSaving = true
        saveError = nil
        Task { @MainActor in
            do {
                if isTodoItem, let todo {
                    try await board.deleteTodo(todo.id)
                } else if let entry = eventEntry {
                    try await board.deleteEvent(dayKey: entry.dayKey, id: entry.event.id, wholeSeries: wholeSeries)
                } else {
                    throw CalendarWriteError.itemMissing
                }
                isSaving = false
                onClose()
            } catch {
                isSaving = false
                saveError = error.localizedDescription
            }
        }
    }
}
