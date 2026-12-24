import AppKit
import Defaults
import EventKit
import SwiftUI

/// Weather, calendar data, display options (full mode only), calendars and reminder lists.
struct CalendarSettings: View {
    var simple: Bool = false
    @ObservedObject private var calendarManager = CalendarManager.shared
    @ObservedObject private var weather = WeatherService.shared
    @Default(.showCalendar) private var showCalendar
    @Default(.weatherEnabled) private var weatherEnabled
    @Default(.weatherFahrenheit) private var weatherFahrenheit
    @Default(.weatherPlaceName) private var weatherPlaceName
    @Default(.hideCompletedReminders) private var hideCompletedReminders
    @Default(.hideAllDayEvents) private var hideAllDayEvents
    @Default(.hideHolidays) private var hideHolidays
    @Default(.autoScrollToNextEvent) private var autoScrollToNextEvent
    @Default(.showFullEventTitles) private var showFullEventTitles
    @Default(.meetingProgressStyle) private var meetingProgressStyle
    @State private var didLoadAuth = false
    @State private var cityDraft = ""
    @State private var cityMessage: String?

    private var cityIsBlank: Bool { cityDraft.trimmingCharacters(in: .whitespaces).isEmpty }

    private func setCity() {
        let name = cityDraft.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        cityMessage = "Looking up \(name)…"
        Task {
            let found = await WeatherService.shared.useManualPlace(named: name)
            cityMessage = found ? "Showing \(Defaults[.weatherPlaceName])." : "Could not find that city."
            if found { cityDraft = "" }
        }
    }

    var body: some View {
        SettingsPage {
            weatherGroup
            SettingsGroup(
                title: "Calendar data",
                footer: "Calendar and to-dos live on the Intent tab, agents and music on Now Playing, files on Shelf."
            ) {
                SettingsToggleRow("Enable calendar data", isOn: $showCalendar)
            }
            if !simple { displayGroup }
            calendarsGroup
            remindersGroup
        }
        .onAppear {
            if didLoadAuth { return }
            didLoadAuth = true
            Task {
                await calendarManager.checkReminderAuthorization()
                await calendarManager.checkCalendarAuthorization()
            }
        }
    }

    private static func hasFullAccess(_ status: EKAuthorizationStatus) -> Bool {
        status == .fullAccess
    }

    private var weatherGroup: some View {
        SettingsGroup(
            title: "Weather",
            footer: "Tap the weather chip under the date to see the hourly forecast. Location is rounded to about 10 km and sent only to Open-Meteo.com. Choose a city to avoid location access entirely."
        ) {
            SettingsToggleRow("Show weather on Today", isOn: $weatherEnabled)
            Divider()
            Picker("Temperature", selection: $weatherFahrenheit) {
                Text("Celsius").tag(false)
                Text("Fahrenheit").tag(true)
            }
            .pickerStyle(.segmented)
            HStack(spacing: 8) {
                TextField("City", text: $cityDraft)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(setCity)
                Button("Set city", action: setCity).disabled(cityIsBlank)
                Button("Use my location") {
                    weather.useCurrentLocation()
                    cityMessage = nil
                }
            }
            SettingsFootnote(
                cityMessage ?? (weatherPlaceName.isEmpty
                    ? "Using your approximate location once you allow it."
                    : "Showing \(weatherPlaceName)."))
        }
    }

    private var displayGroup: some View {
        SettingsGroup(title: "Display") {
            SettingsToggleRow("Hide completed reminders", isOn: $hideCompletedReminders)
            Divider()
            SettingsToggleRow("Hide all-day events", isOn: $hideAllDayEvents)
            Divider()
            SettingsToggleRow(
                "Hide holidays",
                detail: "Holidays come from your Holidays calendar, not Work. Birthdays are separate.",
                isOn: $hideHolidays)
            Divider()
            SettingsToggleRow("Scroll to the next event", isOn: $autoScrollToNextEvent)
            Divider()
            SettingsToggleRow("Show full event titles", isOn: $showFullEventTitles)
            Divider()
            // How the collapsed notch shows a meeting that is under way.
            Picker("Meeting in progress", selection: $meetingProgressStyle) {
                ForEach(MeetingProgressStyle.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
        }
    }

    @ViewBuilder private var calendarsGroup: some View {
        SettingsGroup(title: "Calendars") {
            if !Self.hasFullAccess(calendarManager.calendarAuthorizationStatus) {
                accessDenied("Calendar access is denied. Enable it in System Settings.", button: "Open Calendar Settings", pane: "Privacy_Calendars")
            } else {
                // Plain loop: a nested List inside scrolling content made Settings lag.
                ForEach(calendarManager.eventCalendars) { CalendarSelectionRow(calendar: $0, isEnabled: showCalendar) }
            }
        }
    }

    @ViewBuilder private var remindersGroup: some View {
        SettingsGroup(title: "Reminders") {
            if !Self.hasFullAccess(calendarManager.reminderAuthorizationStatus) {
                accessDenied("Reminder access is denied. Enable it in System Settings.", button: "Open Reminder Settings", pane: "Privacy_Reminders")
            } else {
                ForEach(calendarManager.reminderLists) { CalendarSelectionRow(calendar: $0, isEnabled: showCalendar) }
            }
        }
    }

    private func accessDenied(_ message: String, button: String, pane: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(message).font(.system(size: 12)).foregroundStyle(.red)
            SettingsActionButton(title: button, isProminent: false) {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
    }
}
