//
//  IntentSheetPickers.swift
//  Custom inline pickers — parity with dynamac-web SheetPickers.tsx
//

import SwiftUI
import Defaults
import AppKit

struct IntentMetaField<Content: View>: View {
    let label: String
    let ink: Color
    let isAdd: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(ink.opacity(0.72))
            content()
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(ink)
                .frame(minHeight: 11, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isAdd ? Color.black.opacity(0.09) : Color.black.opacity(0.15))
        )
    }
}

struct IntentCategoryPicker: View {
    @Binding var value: IntentTaskCategory
    let customCategories: [String: IntentCustomCategory]
    let ink: Color
    @Binding var isOpen: Bool

    var body: some View {
        Button { withAnimation(.smooth(duration: 0.22)) { isOpen.toggle() } } label: {
            IntentPickerTrigger(title: IntentPalette.categoryLabel(value, custom: customCategories), ink: ink,
                                color: IntentPalette.categoryColor(value, custom: customCategories), open: isOpen)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Category, \(IntentPalette.categoryLabel(value, custom: customCategories))")
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
    }
}

/// Opens in the sheet itself, below the fields, so nothing floats outside the notch.
struct IntentCategoryPanel: View {
    @Binding var value: IntentTaskCategory
    let customCategories: [String: IntentCustomCategory]
    let onCreateCategory: (String, String) -> String
    let ink: Color
    @Binding var isOpen: Bool
    @State private var creating = false
    @State private var page = 0
    @State private var draft = ""
    @State private var draftColor = IntentCategoryResolver.customPalette[0]
    @State private var usageHistory: [String: IntentCategoryUsage.Entry] = [:]
    private var labelInk: Color { ink }

    private struct Option: Identifiable {
        let id: String
        let label: String
        let color: Color
    }
    private var options: [Option] {
        let base = IntentBuiltinCategory.allCases.map {
            Option(id: $0.rawValue, label: $0.label,
                   color: IntentPalette.categoryColor(IntentTaskCategory(rawValue: $0.rawValue)))
        } + customCategories.values.sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
            .map { Option(id: $0.id, label: $0.label, color: Color(intentHex: $0.colorHex)) }
        let board = IntentPlanBoard.shared
        var counts: [String: Int] = [:]
        var seen = Set<String>()
        for item in board.todos { if seen.insert(item.id).inserted { counts[item.category.rawValue, default: 0] += 1 } }
        for item in board.calendarDays.flatMap(\.events) { if seen.insert(item.id).inserted { counts[item.category.rawValue, default: 0] += 1 } }
        let order = IntentCategoryUsage.ranked(base.map(\.id), relevant: value.rawValue, history: usageHistory, existing: counts)
        let lookup = Dictionary(uniqueKeysWithValues: base.map { ($0.id, $0) })
        return order.compactMap { lookup[$0] }
    }
    private var pageCount: Int { max(1, (options.count + 5) / 6) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(creating ? "New category" : "Choose category").font(.system(size: 17, weight: .semibold))
                    Spacer()
                    if creating {
                        Button("Cancel") { creating = false }.buttonStyle(.plain)
                    }
                }
                if creating {
                    IntentCategoryNameField(text: $draft).frame(height: 28)
                    HStack(spacing: 12) {
                        ForEach(IntentCategoryResolver.customPalette, id: \.self) { hex in
                            Button { draftColor = hex } label: {
                                Circle().fill(Color(intentHex: hex)).frame(width: 28, height: 28)
                                    .overlay {
                                        if draftColor == hex {
                                            Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                                                .foregroundStyle(.white)
                                        }
                                    }
                                    .padding(3)
                                    .overlay(Circle().strokeBorder(draftColor == hex ? labelInk : .clear, lineWidth: 1))
                            }.buttonStyle(.plain)
                                .accessibilityLabel("\(colorName(hex)) category color")
                                .accessibilityAddTraits(draftColor == hex ? .isSelected : [])
                        }
                    }
                    Button("Create category") {
                        let name = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !name.isEmpty else { return }
                        value = IntentTaskCategory(rawValue: onCreateCategory(name, draftColor))
                        draft = ""
                        isOpen = false
                    }.buttonStyle(.borderedProminent).tint(DynamacPalette.cobalt)
                        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        ForEach(Array(options.dropFirst(page * 6).prefix(6))) { option in
                            Button {
                                value = IntentTaskCategory(rawValue: option.id)
                                isOpen = false
                            } label: {
                                HStack(spacing: 8) {
                                    Circle().fill(option.color).frame(width: 12, height: 12)
                                    Text(option.label).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                    Spacer(minLength: 0)
                                    if value.rawValue == option.id {
                                        Image(systemName: "checkmark").font(.system(size: 10, weight: .bold))
                                    }
                                }.foregroundStyle(labelInk).padding(10)
                                    .background(option.color.opacity(value.rawValue == option.id ? 0.25 : 0.10),
                                                in: RoundedRectangle(cornerRadius: 8))
                            }.buttonStyle(.plain).accessibilityLabel(option.label).help(option.label)
                                .accessibilityAddTraits(value.rawValue == option.id ? .isSelected : [])
                        }
                    }
                    HStack {
                        Button { creating = true } label: {
                            Label("New category", systemImage: "plus.circle").font(.system(size: 12, weight: .medium))
                        }.buttonStyle(.plain)
                        Spacer()
                        if pageCount > 1 {
                            Button { page = max(0, page - 1) } label: { Image(systemName: "chevron.left") }
                                .disabled(page == 0).accessibilityLabel("Previous categories")
                            Text("\(page + 1) / \(pageCount)").font(.system(size: 11)).monospacedDigit()
                            Button { page = min(pageCount - 1, page + 1) } label: { Image(systemName: "chevron.right") }
                                .disabled(page >= pageCount - 1).accessibilityLabel("Next categories")
                        }
                    }
                }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(labelInk)
        .background(Color.black.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onAppear { usageHistory = IntentCategoryUsage.load(); page = 0; creating = false }
    }

    private func colorName(_ hex: String) -> String {
        switch hex {
        case "#5c5e5a": return "Graphite"
        case "#d4a017": return "Gold"
        case "#2e8b57": return "Green"
        case "#c45bff": return "Violet"
        case "#e85d75": return "Rose"
        default: return hex
        }
    }
}


struct IntentTimeSlider: View {
    @Binding var valueMinutes: Int?
    let ink: Color
    var label = "Time"
    @Binding var isOpen: Bool

    var body: some View {
        Button { withAnimation(.smooth(duration: 0.22)) { isOpen.toggle() } } label: {
            IntentPickerTrigger(title: valueMinutes.map(IntentTime.minutesToLabel) ?? "Anytime", ink: ink, open: isOpen)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label), \(valueMinutes.map(IntentTime.minutesToLabel) ?? "Anytime")")
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
    }
}

struct IntentTimePanel: View {
    @Binding var valueMinutes: Int?
    let ink: Color
    var allowClear: Bool = true
    var label = "Time"
    @Binding var isOpen: Bool
    @State private var hour = "9"
    @State private var minute = "00"
    @State private var afternoon = false
    @FocusState private var focused: Bool
    @FocusState private var minuteFocused: Bool

    private var draftMinutes: Int? {
        EventTimeInput.minutes(hour: hour, minute: minute, afternoon: afternoon)
    }
    private func apply() {
        guard let draftMinutes else { return }
        valueMinutes = draftMinutes
        isOpen = false
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(label).font(.system(size: 13, weight: .semibold))
            HStack(alignment: .center, spacing: 8) {
                TextField("", text: $hour, prompt: NotchInput.prompt("9")).focused($focused).accessibilityLabel("Hour, 1 to 12")
                    .multilineTextAlignment(.center)
                    .notchInputField(focused: focused, verticalPadding: 6)
                Text(":").font(.system(size: 20, weight: .bold)).accessibilityHidden(true)
                TextField("", text: $minute, prompt: NotchInput.prompt("00")).focused($minuteFocused).accessibilityLabel("Minute, 0 to 59")
                    .multilineTextAlignment(.center)
                    .notchInputField(focused: minuteFocused, verticalPadding: 6)
                Picker("Period", selection: $afternoon) {
                    Text("AM").tag(false)
                    Text("PM").tag(true)
                }.pickerStyle(.segmented).labelsHidden().frame(width: 96)
            }
            .font(.system(size: 20, weight: .semibold)).monospacedDigit()
            .onSubmit { apply() }
            HStack(spacing: 6) {
                ForEach([540, 780, 1020], id: \.self) { minutes in
                    Button(IntentTime.minutesToLabel(minutes)) { valueMinutes = minutes; isOpen = false }
                        .font(.system(size: 11, weight: .medium)).buttonStyle(.bordered)
                }
                if allowClear { Button("Anytime") { valueMinutes = nil; isOpen = false }.font(.system(size: 11, weight: .medium)).buttonStyle(.bordered) }
                Spacer()
                IntentPickerConfirm(title: "Set time", enabled: draftMinutes != nil, action: apply)
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(ink)
        .background(Color.black.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onExitCommand { isOpen = false }
        .onAppear {
            let minutes = valueMinutes ?? 540
            hour = String((minutes / 60) % 12 == 0 ? 12 : (minutes / 60) % 12)
            minute = String(format: "%02d", minutes % 60)
            afternoon = minutes >= 720
            Task { await Task.yield(); focused = true }
        }
    }
}


struct IntentDurationPicker: View {
    @Binding var valueMinutes: Int
    let ink: Color
    @Binding var isOpen: Bool

    var body: some View {
        Button { withAnimation(.smooth(duration: 0.22)) { isOpen.toggle() } } label: {
            IntentPickerTrigger(title: "\(valueMinutes) min", ink: ink, open: isOpen)
        }
        .buttonStyle(.plain).accessibilityLabel("Duration, \(valueMinutes) minutes")
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
    }
}

struct IntentDurationPanel: View {
    @Binding var valueMinutes: Int
    let ink: Color
    @Binding var isOpen: Bool
    @State private var draft = 60

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Duration").font(.system(size: 13, weight: .semibold))
            HStack(spacing: 16) {
                Button { draft = max(15, draft - 15) } label: { Image(systemName: "minus") }
                    .buttonStyle(.bordered).disabled(draft <= 15).accessibilityLabel("Decrease duration")
                Text("\(draft) min").font(.system(size: 20, weight: .medium)).monospacedDigit()
                    .frame(maxWidth: .infinity).accessibilityLabel("\(draft) minutes")
                Button { draft = min(180, draft + 15) } label: { Image(systemName: "plus") }
                    .buttonStyle(.bordered).disabled(draft >= 180).accessibilityLabel("Increase duration")
            }
            HStack(spacing: 6) {
                ForEach([30, 60, 90], id: \.self) { minutes in
                    Button("\(minutes) min") { valueMinutes = minutes; isOpen = false }
                        .font(.system(size: 11, weight: .medium)).buttonStyle(.bordered)
                }
                Spacer()
                IntentPickerConfirm(title: "Set duration") { valueMinutes = draft; isOpen = false }
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(ink)
        .background(Color.black.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onExitCommand { isOpen = false }
        .onAppear { draft = valueMinutes }
    }
}

/// Keep the accent legible even when macOS treats the popover as nonactivating.
private struct IntentPickerConfirm: View {
    let title: String
    var enabled = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white).padding(.horizontal, 14).frame(height: 30)
                .background(DynamacPalette.cobalt, in: RoundedRectangle(cornerRadius: 8))
                .opacity(enabled ? 1 : 0.45)
        }.buttonStyle(.plain).disabled(!enabled)
    }
}

/// The whole field is interactive, including the arrow and the empty space beside it.
private struct IntentPickerTrigger: View {
    let title: String
    let ink: Color
    var color: Color? = nil
    var open = false
    var body: some View {
        HStack(spacing: 7) {
            if let color { Circle().fill(color).frame(width: 10, height: 10).accessibilityHidden(true) }
            Text(title).lineLimit(1)
            Spacer(minLength: 4)
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                .rotationEffect(.degrees(open ? 180 : 0))
                .frame(width: 24, height: 24).accessibilityHidden(true)
        }
        .font(.system(size: 12, weight: .semibold)).foregroundStyle(ink)
        .frame(maxWidth: .infinity, minHeight: 24).contentShape(Rectangle())
    }
}


struct IntentStatusPicker: View {
    @Binding var value: IntentTaskStatus
    let ink: Color
    let isAdd: Bool
    var disabled: Bool = false

    var body: some View {
        Menu {
            ForEach(IntentTaskStatus.allCases, id: \.self) { status in
                Button {
                    value = status
                } label: {
                    if value == status { Label(status.rawValue, systemImage: "checkmark") }
                    else { Text(status.rawValue) }
                }
            }
        } label: {
            Text(value.rawValue).foregroundStyle(ink).font(.system(size: 12, weight: .semibold))
        }
        .menuStyle(.borderlessButton).disabled(disabled)
        .accessibilityLabel("Task status, \(value.rawValue)")
    }
}

/// Popovers in the nonactivating notch need a native first responder for typing.
private struct IntentCategoryNameField: NSViewRepresentable {
    @Binding var text: String

    func makeNSView(context: Context) -> CategoryTextField {
        let field = CategoryTextField()
        field.placeholderString = "Category name"
        field.setAccessibilityLabel("Category name")
        field.font = .systemFont(ofSize: 14)
        field.bezelStyle = .roundedBezel
        // Dark field with white text, as in every other notch input.
        field.appearance = NSAppearance(named: .darkAqua)
        field.drawsBackground = true
        field.backgroundColor = NSColor(red: 0.105, green: 0.088, blue: 0.075, alpha: 1)
        field.textColor = .white
        field.isEditable = true
        field.isSelectable = true
        field.delegate = context.coordinator
        field.stringValue = text
        return field
    }
    func updateNSView(_ field: CategoryTextField, context: Context) {
        context.coordinator.text = $text
        if field.stringValue != text { field.stringValue = text }
    }
    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }
        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            text.wrappedValue = field.stringValue
        }
    }
    final class CategoryTextField: NSTextField {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, let window = self.window else { return }
                window.makeKey()
                window.makeFirstResponder(self)
            }
        }
    }
}


/// A month at a time, opening inside the sheet. Any day can be picked without stepping through the ones between.
struct IntentDatePanel: View {
    @Binding var dayKey: String
    let ink: Color
    @Binding var isOpen: Bool
    @State private var month: Date

    init(dayKey: Binding<String>, ink: Color, isOpen: Binding<Bool>) {
        _dayKey = dayKey
        self.ink = ink
        _isOpen = isOpen
        let selected = IntentCalendarMapper.date(fromDayKey: dayKey.wrappedValue) ?? Date()
        let comps = Calendar.current.dateComponents([.year, .month], from: selected)
        _month = State(initialValue: Calendar.current.date(from: comps) ?? selected)
    }

    private var calendar: Calendar { .current }
    private var today: Date { calendar.startOfDay(for: Date()) }
    private var selected: Date? { IntentCalendarMapper.date(fromDayKey: dayKey) }

    private var title: String { month.formatted(.dateTime.month(.wide).year()) }

    /// Seven weekday initials starting on the user's first weekday.
    private var weekdays: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    /// Dates of the month, with nil for the empty cells before the first day.
    private var cells: [Date?] {
        guard let range = calendar.range(of: .day, in: .month, for: month),
              let first = calendar.date(from: calendar.dateComponents([.year, .month], from: month)) else { return [] }
        let lead = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: lead) + range.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: first) }
    }

    private func shift(_ months: Int) {
        if let next = calendar.date(byAdding: .month, value: months, to: month) { month = next }
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Text(title).font(.system(size: 13, weight: .bold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                navButton("chevron.left", "Previous month") { shift(-1) }
                Button("Today") {
                    dayKey = IntentCalendarMapper.dayKey(for: today)
                    isOpen = false
                }
                .buttonStyle(.plain).font(.system(size: 10, weight: .bold))
                .padding(.horizontal, 8).frame(height: 20)
                .background(Capsule().fill(Color.black.opacity(0.14)))
                navButton("chevron.right", "Next month") { shift(1) }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol).font(.system(size: 9, weight: .semibold)).foregroundStyle(ink.opacity(0.6)).frame(height: 14)
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, date in
                    if let date {
                        dayCell(date)
                    } else {
                        Color.clear.frame(height: 22)
                    }
                }
            }
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(ink)
        .background(Color.black.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onExitCommand { isOpen = false }
    }

    private func dayCell(_ date: Date) -> some View {
        let isSelected = selected.map { calendar.isDate($0, inSameDayAs: date) } ?? false
        let isToday = calendar.isDate(today, inSameDayAs: date)
        return Button {
            dayKey = IntentCalendarMapper.dayKey(for: date)
            isOpen = false
        } label: {
            Text("\(calendar.component(.day, from: date))")
                .font(.system(size: 11, weight: isSelected ? .bold : .medium)).monospacedDigit()
                .frame(maxWidth: .infinity).frame(height: 22)
                .foregroundStyle(isSelected ? Color.white : ink)
                .background(Circle().fill(isSelected ? Color(red: 0.105, green: 0.088, blue: 0.075) : .clear))
                .overlay(Circle().strokeBorder(ink.opacity(isToday && !isSelected ? 0.55 : 0), lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func navButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 9, weight: .bold)).frame(width: 22, height: 20)
                .background(Circle().fill(Color.black.opacity(0.14)))
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }
}
