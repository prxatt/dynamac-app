import Defaults
import SwiftUI

/// Header and closed-notch battery: optional percentage, glyph and a status icon.
struct DynamacBatteryView: View {
    var batteryWidth: CGFloat = 26
    var isCharging = false
    var isInLowPowerMode = false
    var isPluggedIn = false
    var levelBattery: Float = 0
    var maxCapacity: Float = 100
    var timeToFullCharge = 0
    var isForNotification = false
    var showIndicator = true

    @Default(.showBatteryPercentage) private var showPercentage
    @State private var popoverShown = false
    @State private var overButton = false
    @State private var overPopover = false

    var body: some View {
        HStack(spacing: 4) {
            if showPercentage && showIndicator {
                Text(BatteryPalette.percentText(level: levelBattery))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(DynamacChrome.secondaryLabel())
            }
            BatteryGlyph(
                width: batteryWidth,
                level: levelBattery,
                isCharging: isCharging,
                isPluggedIn: isPluggedIn,
                isLowPower: isInLowPowerMode,
                isForNotification: isForNotification
            )
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            guard !isForNotification else { return }
            overButton = hovering
            if hovering { popoverShown = true } else { scheduleHide() }
        }
        .popover(isPresented: $popoverShown, arrowEdge: .bottom) {
            BatteryMenuView(
                level: levelBattery,
                isCharging: isCharging,
                isPluggedIn: isPluggedIn,
                isLowPower: isInLowPowerMode,
                timeToFull: timeToFullCharge
            )
            .onHover { inside in
                overPopover = inside
                if !inside { scheduleHide() }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Battery")
        .accessibilityValue(accessibilityValue)
    }

    private var accessibilityValue: String {
        let state = isCharging ? "charging" : (isPluggedIn ? "plugged in" : "on battery")
        return "\(BatteryPalette.percentText(level: levelBattery)), \(state)"
    }

    private func scheduleHide() {
        Task {
            try? await Task.sleep(for: .milliseconds(250))
            if !overButton && !overPopover { popoverShown = false }
        }
    }
}

/// Horizontal battery outline with a proportional fill.
struct BatteryGlyph: View {
    let width: CGFloat
    let level: Float
    let isCharging: Bool
    let isPluggedIn: Bool
    let isLowPower: Bool
    let isForNotification: Bool

    @Default(.showPowerStatusIcons) private var showStatusIcons

    private var bodyWidth: CGFloat { max(12, width) }
    private var bodyHeight: CGFloat { bodyWidth * 0.5 }
    private var tint: Color {
        BatteryPalette.fillColor(level: level, isCharging: isCharging, isPluggedIn: isPluggedIn, isLowPower: isLowPower)
    }

    var body: some View {
        HStack(spacing: 1) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: bodyHeight * 0.3, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.4), lineWidth: 1)
                RoundedRectangle(cornerRadius: bodyHeight * 0.2, style: .continuous)
                    .fill(tint)
                    .frame(width: max(0, (bodyWidth - 4) * BatteryPalette.fillFraction(level: level)))
                    .padding(2)
                statusIcon
                    .frame(width: bodyWidth, height: bodyHeight)
            }
            .frame(width: bodyWidth, height: bodyHeight)
            Capsule()
                .fill(Color.primary.opacity(0.4))
                .frame(width: 1.5, height: bodyHeight * 0.4)
        }
        .animation(.smooth(duration: 0.25), value: level)
    }

    @ViewBuilder private var statusIcon: some View {
        if isForNotification || showStatusIcons {
            if isCharging {
                Image(systemName: "bolt.fill")
                    .font(.system(size: bodyHeight * 0.6, weight: .bold))
                    .foregroundStyle(.white, .black)
                    .shadow(color: .black.opacity(0.5), radius: 1)
            } else if isPluggedIn {
                Image(systemName: "powerplug.portrait.fill")
                    .font(.system(size: bodyHeight * 0.55, weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.5), radius: 1)
            }
        }
    }
}
