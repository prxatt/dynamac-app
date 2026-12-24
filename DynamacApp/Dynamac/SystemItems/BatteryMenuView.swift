import Defaults
import SwiftUI

/// Popover with battery details and the battery-related toggles.
struct BatteryMenuView: View {
    let level: Float
    let isCharging: Bool
    let isPluggedIn: Bool
    let isLowPower: Bool
    let timeToFull: Int

    @Default(.showBatteryIndicator) private var showIndicator
    @Default(.showBatteryPercentage) private var showPercentage
    @Default(.showPowerStatusNotifications) private var showNotifications
    @Default(.showPowerStatusIcons) private var showIcons

    private var subtitle: String {
        if isCharging { return "Charging" }
        return isPluggedIn ? "Connected to power" : "On battery"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Battery").font(.system(size: 13, weight: .semibold))
                    Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 16)
                Text(BatteryPalette.percentText(level: level))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
            if isLowPower {
                Label("Low Power Mode", systemImage: "bolt.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.yellow)
            }
            if isCharging && timeToFull > 0 {
                Text("Full in about \(timeToFull) min")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Divider()
            Toggle("Battery indicator", isOn: $showIndicator)
            Toggle("Show percentage", isOn: $showPercentage)
            Toggle("Power notifications", isOn: $showNotifications)
            Toggle("Power status icons", isOn: $showIcons)
            Button("Battery Settings…", action: openBatterySettings)
                .buttonStyle(.link)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .font(.system(size: 11))
        .padding(14)
        .frame(width: 230)
    }

    private func openBatterySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}
