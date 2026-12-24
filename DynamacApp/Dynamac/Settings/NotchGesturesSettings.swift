import AppKit
import Defaults
import LaunchAtLogin
import SwiftUI

struct NotchGesturesSettings: View {
    @ObservedObject private var coordinator = DynamacViewCoordinator.shared
    @Default(.menubarIcon) private var menubarIcon
    @Default(.showOnAllDisplays) private var showOnAllDisplays
    @Default(.automaticallySwitchDisplay) private var autoSwitchDisplay
    @Default(.notchHeightMode) private var notchMode
    @Default(.notchHeight) private var notchHeight
    @Default(.nonNotchHeightMode) private var nonNotchMode
    @Default(.nonNotchHeight) private var nonNotchHeight
    @Default(.openNotchOnHover) private var openOnHover
    @Default(.enableHaptics) private var haptics
    @Default(.minimumHoverDuration) private var hoverDelay
    @Default(.playLaunchSoundOnSystemBoot) private var welcomeSound
    @Default(.enableGestures) private var gestures
    @Default(.closeGestureEnabled) private var closeGesture
    @Default(.gestureSensitivity) private var sensitivity
    @State private var screens: [DisplayChoice] = []

    private struct DisplayChoice: Identifiable, Hashable {
        let id: String
        let name: String
    }

    var body: some View {
        SettingsPage {
            SettingsGroup(title: "System") {
                SettingsToggleRow("Show menu bar icon", isOn: $menubarIcon)
                Divider()
                LaunchAtLogin.Toggle { SettingsRowLabel(title: "Launch at login") }
                Divider()
                SettingsToggleRow("Show on all displays", isOn: $showOnAllDisplays)
                Divider()
                SettingsPickerRow(title: "Preferred display", selection: preferredDisplay) {
                    ForEach(screens) { Text($0.name).tag($0.id) }
                }
                .disabled(showOnAllDisplays)
                Divider()
                SettingsToggleRow("Automatically switch displays", isOn: $autoSwitchDisplay)
                    .disabled(showOnAllDisplays)
            }
            SettingsGroup(title: "Notch size") {
                SettingsPickerRow(title: "Height on notch displays", selection: $notchMode) {
                    Text("Match real notch").tag(WindowHeightMode.matchRealNotchSize)
                    Text("Match menu bar").tag(WindowHeightMode.matchMenuBar)
                    Text("Custom").tag(WindowHeightMode.custom)
                }
                if notchMode == .custom {
                    SettingsSliderRow(
                        title: "Custom height", valueText: "\(Int(notchHeight)) pt",
                        value: notchHeightBinding, range: 15...45)
                }
                Divider()
                SettingsPickerRow(title: "Height on other displays", selection: $nonNotchMode) {
                    Text("Match menu bar").tag(WindowHeightMode.matchMenuBar)
                    Text("Match real notch").tag(WindowHeightMode.matchRealNotchSize)
                    Text("Custom").tag(WindowHeightMode.custom)
                }
                if nonNotchMode == .custom {
                    SettingsSliderRow(
                        title: "Custom height", valueText: "\(Int(nonNotchHeight)) pt",
                        value: nonNotchHeightBinding, range: 0...40)
                }
            }
            SettingsGroup(title: "Behavior") {
                SettingsToggleRow("Open notch on hover", isOn: $openOnHover)
                Divider()
                SettingsToggleRow("Haptic feedback", isOn: $haptics)
                Divider()
                SettingsToggleRow("Remember last tab", isOn: $coordinator.openLastTabByDefault)
                Divider()
                SettingsToggleRow(
                    "Welcome sound",
                    detail: "The same stinger as first setup, about 17 seconds. It plays at most once per restart.",
                    isOn: $welcomeSound)
                if openOnHover {
                    Divider()
                    SettingsSliderRow(
                        title: "Hover delay", valueText: hoverDelay.formatted(.number.precision(.fractionLength(1))) + " s",
                        value: hoverDelayBinding, range: 0...1, step: 0.1)
                }
            }
            SettingsGroup(
                title: "Gestures", badge: "Beta",
                footer: "With hover turned off, swipe two fingers up to close the notch and down to open it."
            ) {
                SettingsToggleRow("Enable gestures", isOn: $gestures)
                    .disabled(!openOnHover)
                if gestures {
                    Divider()
                    SettingsToggleRow("Close gesture", isOn: $closeGesture)
                    Divider()
                    SettingsSliderRow(
                        title: "Gesture sensitivity", valueText: sensitivityLabel,
                        value: sensitivityBinding, range: 0...2)
                }
            }
            ChargeSettings()
            HStack {
                Spacer()
                SettingsActionButton(title: "Quit DynaMac", systemImage: "power", isProminent: false) {
                    NSApplication.shared.terminate(nil)
                }
            }
        }
        .onAppear { if screens.isEmpty { loadScreens() } }
        .onChange(of: showOnAllDisplays) { NotificationCenter.default.post(name: .showOnAllDisplaysChanged, object: nil) }
        .onChange(of: autoSwitchDisplay) { NotificationCenter.default.post(name: .automaticallySwitchDisplayChanged, object: nil) }
        // The value is written before the notification so the notch resizes once.
        .onChange(of: notchMode) { _, mode in
            notchHeight = mode == .matchMenuBar ? 44 : 38
            NotificationCenter.default.post(name: .notchHeightChanged, object: nil)
        }
        .onChange(of: nonNotchMode) { _, mode in
            nonNotchHeight = mode == .matchMenuBar ? 24 : 32
            NotificationCenter.default.post(name: .notchHeightChanged, object: nil)
        }
        .onChange(of: openOnHover) { _, hover in
            if !hover { gestures = true }
        }
    }

    private func loadScreens() {
        screens = NSScreen.screens.compactMap { screen in
            screen.displayUUID.map { DisplayChoice(id: $0, name: screen.localizedName) }
        }
    }

    private var preferredDisplay: Binding<String> {
        Binding(
            get: { coordinator.preferredScreenUUID ?? NSScreen.main?.displayUUID ?? "" },
            set: { coordinator.preferredScreenUUID = $0 })
    }

    private var notchHeightBinding: Binding<Double> {
        heightBinding(get: { notchHeight }, set: { notchHeight = $0 })
    }

    private var nonNotchHeightBinding: Binding<Double> {
        heightBinding(get: { nonNotchHeight }, set: { nonNotchHeight = $0 })
    }

    private func heightBinding(get: @escaping () -> CGFloat, set: @escaping (CGFloat) -> Void) -> Binding<Double> {
        Binding(
            get: { Double(get()) },
            set: {
                set(CGFloat($0))
                NotificationCenter.default.post(name: .notchHeightChanged, object: nil)
            })
    }

    private var hoverDelayBinding: Binding<Double> {
        Binding(
            get: { hoverDelay },
            set: {
                hoverDelay = $0
                // Historical: nudges the hover monitor to refresh.
                NotificationCenter.default.post(name: .notchHeightChanged, object: nil)
            })
    }

    /// Three stops: 100 is the most sensitive, 300 the least.
    private var sensitivityBinding: Binding<Double> {
        Binding(
            get: { sensitivity <= 100 ? 0 : sensitivity >= 300 ? 2 : 1 },
            set: { sensitivity = [100, 200, 300][Int($0.rounded())] })
    }

    private var sensitivityLabel: String {
        sensitivity <= 100 ? "High" : sensitivity >= 300 ? "Low" : "Medium"
    }
}
