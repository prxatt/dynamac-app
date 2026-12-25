import Defaults
import SwiftUI

/// The top row of the open notch: tab switcher on the left, then either an inline
/// volume/brightness HUD or the trailing controls (camera, agents, settings, battery).
/// The caller owns the row height, z-order and hit shape.
struct DynamacHeader: View {
    @EnvironmentObject private var vm: DynamacViewModel
    @ObservedObject private var coordinator = DynamacViewCoordinator.shared
    @ObservedObject private var battery = BatteryStatusViewModel.shared

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Default(.showMirror) private var showMirror
    @Default(.nowPlayingOnly) private var foldedAgents
    @Default(.agentsAlwaysVisible) private var agentsAlwaysVisible
    private var nowPlayingOnly: Bool { foldedAgents && !agentsAlwaysVisible }
    @Default(.settingsIconInNotch) private var settingsIconInNotch
    @Default(.showBatteryIndicator) private var showBatteryIndicator
    @Default(.showOpenNotchHUD) private var showOpenNotchHUD

    private var isOpen: Bool { vm.notchState == .open }

    /// All three conditions are required, otherwise stale HUDs stick or controls vanish.
    private var showsHUD: Bool {
        coordinator.sneakPeek.type.isHUDClass && coordinator.sneakPeek.show && showOpenNotchHUD
    }

    var body: some View {
        HStack(spacing: 8) {
            if isOpen {
                TabSelectionView()
                    .environmentObject(vm)
                    .layoutPriority(1)

                Spacer(minLength: 0)

                trailing
                    .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: showsHUD)
            }
        }
        .font(.system(.headline, design: .rounded))
        .foregroundStyle(.secondary)
        .frame(maxHeight: .infinity, alignment: .center)
        .opacity(isOpen ? 1 : 0)
        .allowsHitTesting(isOpen)
        .animation(.easeOut(duration: 0.15), value: isOpen)
    }

    @ViewBuilder
    private var trailing: some View {
        if showsHUD {
            OpenNotchHUD(
                type: $coordinator.sneakPeek.type,
                value: $coordinator.sneakPeek.value,
                icon: $coordinator.sneakPeek.icon
            )
            .transition(.scale(scale: 0.8).combined(with: .opacity))
        } else {
            controls
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            if showMirror {
                HeaderIconButton(systemName: "web.camera", label: "Camera preview") {
                    vm.toggleCameraPreview()
                }
            }

            if nowPlayingOnly && coordinator.currentView == .home {
                HeaderAgentOrbs()
            }

            if settingsIconInNotch {
                HeaderIconButton(systemName: "gearshape", label: "Settings") {
                    DispatchQueue.main.async {
                        SettingsWindowController.shared.showWindow()
                    }
                }
            }

            DynamacBatteryView(
                batteryWidth: 26,
                isCharging: battery.isCharging,
                isInLowPowerMode: battery.isInLowPowerMode,
                isPluggedIn: battery.isPluggedIn,
                levelBattery: battery.levelBattery,
                maxCapacity: battery.maxCapacity,
                timeToFullCharge: battery.timeToFullCharge,
                isForNotification: false,
                showIndicator: showBatteryIndicator
            )
        }
        .transition(.opacity)
    }
}

#Preview {
    DynamacHeader()
        .environmentObject(DynamacViewModel())
        .frame(width: 520, height: 40)
        .background(.black)
}
