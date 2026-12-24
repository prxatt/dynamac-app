import Defaults
import SwiftUI

/// Collapsed notch and battery switches. Shown inside Advanced > Notch & gestures.
struct ChargeSettings: View {
    @Default(.collapsedStatusWings) private var statusWings
    @Default(.collapsedNextEventCue) private var nextEventCue
    @Default(.collapsedLowBatteryAlert) private var lowBatteryAlert
    @Default(.showBatteryIndicator) private var batteryIndicator
    @Default(.showPowerStatusNotifications) private var powerNotices
    @Default(.showBatteryPercentage) private var batteryPercentage
    @Default(.showPowerStatusIcons) private var powerIcons

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SettingsGroup(
                title: "Collapsed notch",
                footer: "The notch grows only when something needs you: an agent, a meeting about to start, or low battery at 20%, 10% and 5%. Focus and live music take priority."
            ) {
                SettingsToggleRow("Show agents and meetings on the collapsed notch", isOn: $statusWings)
                Divider()
                SettingsToggleRow("Show a meeting starting soon when no agent needs you", isOn: $nextEventCue)
                    .disabled(!statusWings)
                Divider()
                SettingsToggleRow("Warn briefly when the battery gets low", isOn: $lowBatteryAlert)
            }
            SettingsGroup(title: "Battery") {
                SettingsToggleRow("Show battery indicator", isOn: $batteryIndicator)
                Divider()
                SettingsToggleRow(
                    "Show charging and plug-in notices on the collapsed notch",
                    detail: "Off by default. Each notice appears for three seconds when you plug in, unplug or reach full charge, never continuously. Low battery warnings have their own switch above.",
                    isOn: $powerNotices)
                Divider()
                SettingsToggleRow("Show battery percentage", isOn: $batteryPercentage)
                Divider()
                SettingsToggleRow("Show power status icons", isOn: $powerIcons)
            }
        }
        .task {
            // Side-effect-only warm-up so the helper reports its Accessibility state.
            _ = await XPCHelperClient.shared.isAccessibilityAuthorized()
        }
    }
}
