import AVFoundation
import Defaults
import SwiftUI

struct AppearanceDetailsSettings: View {
    @ObservedObject private var coordinator = DynamacViewCoordinator.shared
    @Default(.dynamacGlassStyle) private var glassStyle
    @Default(.settingsIconInNotch) private var settingsIcon
    @Default(.coloredSpectrogram) private var coloredSpectrogram
    @Default(.playerColorTinting) private var playerTinting
    @Default(.lightingEffect) private var lighting
    @Default(.sliderColor) private var sliderColor
    @Default(.useMusicVisualizer) private var useVisualizer
    @Default(.showMirror) private var showMirror
    @Default(.mirrorShape) private var mirrorShape
    @Default(.showNotHumanFace) private var inactiveMark
    @State private var hasCamera = true

    var body: some View {
        SettingsPage {
            SettingsGroup(
                title: "Surface",
                footer: "Glass follows your wallpaper. Solid dark keeps the surface opaque."
            ) {
                SettingsPickerRow(title: "Notch surface", selection: $glassStyle) {
                    ForEach(DynamacGlassStyle.allCases) { Text($0.displayName).tag($0) }
                }
                Divider()
                SettingsToggleRow("Always show tabs", isOn: $coordinator.alwaysShowTabs)
                Divider()
                SettingsToggleRow("Show settings icon in notch", isOn: $settingsIcon)
            }
            SettingsGroup(title: "Media") {
                SettingsToggleRow("Colored spectrogram", isOn: $coloredSpectrogram)
                Divider()
                SettingsToggleRow("Player tinting", isOn: $playerTinting)
                Divider()
                SettingsToggleRow("Blur behind album art", isOn: $lighting)
                Divider()
                SettingsPickerRow(title: "Slider color", selection: $sliderColor) {
                    ForEach(SliderColorEnum.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            }
            SettingsGroup(
                title: "Music live activity animation", badge: "Coming soon",
                footer: "Custom animations are saved now and start playing in a later update."
            ) {
                SettingsToggleRow("Use a custom animation", isOn: $useVisualizer)
                    .disabled(true)
                Divider()
                VisualizerLibrary()
            }
            SettingsGroup(title: "Extras") {
                SettingsToggleRow(
                    "Enable mirror",
                    detail: hasCamera ? "A live camera preview in the notch. It never records." : "No camera was found on this Mac.",
                    isOn: $showMirror)
                    .disabled(!hasCamera)
                Divider()
                SettingsPickerRow(title: "Mirror shape", selection: $mirrorShape) {
                    Text("Circle").tag(MirrorShapeEnum.circle)
                    Text("Rectangle").tag(MirrorShapeEnum.rectangle)
                }
                .disabled(!showMirror)
                Divider()
                SettingsToggleRow("Show the Threefold mark while inactive", isOn: $inactiveMark)
            }
        }
        .onAppear { hasCamera = AVCaptureDevice.default(for: .video) != nil }
    }
}
