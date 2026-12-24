import AppKit
import Defaults
import SwiftUI

struct TroubleshootingSettings: View {
    @Default(.useCustomAccentColor) private var useCustom
    @Default(.customAccentColorData) private var accentData
    @Default(.enableShadow) private var shadow
    @Default(.cornerRadiusScaling) private var cornerScaling
    @Default(.extendHoverArea) private var extendHover
    @Default(.hideTitleBar) private var hideTitleBar
    @Default(.hideFromScreenRecording) private var hideFromRecording
    @State private var customColor = Color.blue
    @State private var presetIndex: Int?

    var body: some View {
        SettingsPage {
            SettingsGroup(title: "Accent color") {
                Picker("Accent color", selection: $useCustom) {
                    Text("System").tag(false)
                    Text("Custom").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                if useCustom {
                    HStack(spacing: 6) {
                        ForEach(Array(AccentPalette.presets.enumerated()), id: \.element.id) { index, preset in
                            AccentSwatch(name: preset.name, color: Color(nsColor: preset.nsColor), isSelected: presetIndex == index) {
                                choose(preset.nsColor)
                            }
                        }
                    }
                    ColorPicker("Other color", selection: pickerBinding, supportsOpacity: false)
                        .font(.system(size: 13))
                } else {
                    HStack(spacing: 10) {
                        Circle().fill(Color(nsColor: .controlAccentColor)).frame(width: 18, height: 18)
                            .overlay(Circle().strokeBorder(.primary.opacity(0.25), lineWidth: 0.6))
                            .accessibilityHidden(true)
                        SettingsFootnote("Using the accent color from System Settings.")
                    }
                }
            }
            SettingsGroup(title: "Window appearance") {
                SettingsToggleRow("Window shadow", isOn: $shadow)
                Divider()
                SettingsToggleRow("Scale corner radius with the notch", isOn: $cornerScaling)
            }
            SettingsGroup(title: "Window behavior") {
                SettingsToggleRow("Extend the hover area", isOn: $extendHover)
                Divider()
                SettingsToggleRow("Hide the title bar", isOn: $hideTitleBar)
                Divider()
                SettingsToggleRow("Hide from screen recording", isOn: $hideFromRecording)
            }
        }
        .onAppear(perform: loadStoredColor)
        .onChange(of: useCustom) { _, custom in
            if custom, accentData == nil { choose(AccentPalette.presets[0].nsColor) }
            notify()
        }
    }

    private var pickerBinding: Binding<Color> {
        Binding(get: { customColor }, set: { choose(NSColor($0)) })
    }

    private func loadStoredColor() {
        guard let stored = AccentPalette.unarchive(accentData) else { return }
        customColor = Color(nsColor: stored)
        presetIndex = AccentPalette.matchingPreset(for: stored)
    }

    private func choose(_ color: NSColor) {
        customColor = Color(nsColor: color)
        presetIndex = AccentPalette.matchingPreset(for: color)
        accentData = AccentPalette.archive(color)
        notify()
    }

    private func notify() {
        let accentChanged = Notification.Name("AccentColorChanged")
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: accentChanged, object: nil)
        }
    }
}
