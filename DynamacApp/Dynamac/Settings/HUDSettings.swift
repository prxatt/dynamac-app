import Defaults
import SwiftUI

struct HUDSettings: View {
    @ObservedObject private var access = DynamacAccessibilityMonitor.shared
    @Default(.hudReplacement) private var hudReplacement
    @Default(.optionKeyAction) private var optionKeyAction
    @Default(.enableGradient) private var gradient
    @Default(.systemEventIndicatorShadow) private var glow
    @Default(.systemEventIndicatorUseAccent) private var useAccent
    @Default(.showOpenNotchHUD) private var openHUD
    @Default(.showOpenNotchHUDPercentage) private var openPercentage
    @Default(.inlineHUD) private var inlineHUD
    @Default(.showClosedNotchHUDPercentage) private var closedPercentage
    @Default(.agentPreviewAllTabs) private var allTabs
    @Default(.agentPreviewShowCursor) private var showCursor
    @Default(.agentPreviewShowClaude) private var showClaude
    @Default(.agentPreviewShowCodex) private var showCodex
    @State private var helperAuthorized = false

    /// Reads as off while the helper lacks access, without rewriting the stored choice.
    private var replacementOn: Bool { hudReplacement && helperAuthorized }

    private var replacementBinding: Binding<Bool> {
        Binding(get: { replacementOn }, set: { hudReplacement = $0 })
    }

    var body: some View {
        SettingsPage {
            replacementGroup
            LiveStatusGroup()
            SettingsGroup(
                title: "Agent preview",
                footer: "Choose which agent windows appear in the LIVE panel."
            ) {
                SettingsToggleRow("List every open window", detail: "Off shows one row per app.", isOn: $allTabs)
                Divider()
                SettingsToggleRow("Show Cursor", isOn: $showCursor)
                Divider()
                SettingsToggleRow("Show Claude", isOn: $showClaude)
                Divider()
                SettingsToggleRow("Show Codex", isOn: $showCodex)
            }
            hudOptions
        }
        .onAppear {
            XPCHelperClient.shared.startMonitoringAccessibilityAuthorization()
            access.refreshAfterReturningFromSettings()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            access.refreshAfterReturningFromSettings()
        }
        .onDisappear { XPCHelperClient.shared.stopMonitoringAccessibilityAuthorization() }
        .task { helperAuthorized = await XPCHelperClient.shared.isAccessibilityAuthorized() }
        .onReceive(NotificationCenter.default.publisher(for: .accessibilityAuthorizationChanged)) { note in
            if let granted = note.userInfo?["granted"] as? Bool { helperAuthorized = granted }
        }
        .onChange(of: inlineHUD) { _, inline in
            if inline {
                withAnimation(.smooth(duration: 0.25)) {
                    glow = false
                    gradient = false
                }
            }
        }
    }

    private var replacementGroup: some View {
        SettingsGroup(title: "Replace system HUD") {
            SettingsToggleRow(
                "Replace the system volume and brightness HUD",
                detail: "Shows them in the notch instead.",
                isOn: replacementBinding)
                .disabled(!helperAuthorized)
            if !helperAuthorized {
                SettingsFootnote("The DynaMac helper needs Accessibility access to see media and brightness keys.")
                SettingsActionButton(title: "Open Accessibility Settings", isProminent: false) {
                    access.openSettings()
                    XPCHelperClient.shared.requestAccessibilityAuthorization()
                }
            }
            if !access.isTrusted {
                Divider()
                SettingsFootnote("The app and its helper are separate. DynaMac itself also needs access to read agent windows.")
                SettingsActionButton(title: "Enable DynaMac for Agents", isProminent: false) {
                    access.requestAccess(force: true)
                }
            }
        }
    }

    @ViewBuilder private var hudOptions: some View {
        SettingsGroup(title: "HUD options", footer: replacementOn ? nil : "Turn on Replace system HUD to change these.") {
            SettingsPickerRow(title: "Option key behavior", selection: $optionKeyAction) {
                ForEach(OptionKeyAction.allCases) { Text($0.rawValue).tag($0) }
            }
            Divider()
            SettingsPickerRow(title: "Progress bar style", selection: $gradient) {
                Text("Hierarchical").tag(false)
                Text("Gradient").tag(true)
            }
            Divider()
            SettingsToggleRow("Glow", isOn: $glow)
            Divider()
            SettingsToggleRow("Tint with accent color", isOn: $useAccent)
        }
        .disabled(!replacementOn)
        SettingsGroup(title: "Open notch", badge: "Beta") {
            SettingsToggleRow("Show the HUD in the open notch", isOn: $openHUD)
            Divider()
            SettingsToggleRow("Show percentage", isOn: $openPercentage)
                .disabled(!openHUD)
        }
        .disabled(!replacementOn)
        SettingsGroup(title: "Closed notch") {
            SettingsPickerRow(title: "HUD style", selection: $inlineHUD) {
                Text("Default").tag(false)
                Text("Inline").tag(true)
            }
            Divider()
            SettingsToggleRow("Show percentage", isOn: $closedPercentage)
        }
        .disabled(!replacementOn)
    }
}
