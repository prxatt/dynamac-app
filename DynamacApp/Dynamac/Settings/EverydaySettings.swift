import Defaults
import LaunchAtLogin
import SwiftUI

struct EverydaySettings: View {
    @Default(.dynamacGlassStyle) private var style
    @Default(.enableGestures) private var enableGestures
    @Default(.openNotchOnHover) private var openOnHover
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SettingsCard {
                    Defaults.Toggle(key: .openNotchOnHover) {
                        settingLabel("Open on hover", detail: "Move to the notch to open it.", icon: "cursorarrow", color: DynamacPalette.cobalt)
                    }
                    Divider()
                    LaunchAtLogin.Toggle {
                        settingLabel("Launch at login", detail: "Ready when your Mac starts.", icon: "power", color: DynamacPalette.cobalt)
                    }
                    Divider()
                    Defaults.Toggle(key: .showOnLockScreen) {
                        settingLabel("Show on the lock screen", detail: "Charging and live agent activity stay visible while your Mac is locked. Off by default: anyone nearby can see them.", icon: "lock.display", color: DynamacPalette.cobalt)
                    }
                    Divider()
                    Defaults.Toggle(key: .menubarIcon) {
                        settingLabel("Menu bar icon", detail: "Another way to reach DynaMac. When it is off, open DynaMac again from Spotlight or Finder to get Settings.", icon: "menubar.rectangle", color: DynamacPalette.cobalt)
                    }
                }
                SettingsCard {
                    Defaults.Toggle(key: .playLaunchSoundOnSystemBoot) {
                        settingLabel("Welcome sound", detail: "Once after your Mac restarts.", icon: "waveform", color: DynamacPalette.persimmon)
                    }
                    HStack {
                        Spacer()
                        Button {
                            AudioPlayer.shared.play(fileName: "dynamac-launch", fileExtension: "m4a")
                        } label: {
                            Label("Preview", systemImage: "play.fill")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(DynamacPalette.cobalt)
                        .foregroundStyle(.white)
                        .accessibilityLabel("Preview welcome sound")
                    }
                }
            }
            .padding(.horizontal, 24).padding(.bottom, 24)
        }
        // Without hover, gestures are the only way to open the notch.
        .onChange(of: openOnHover) { _, hover in
            if !hover { enableGestures = true }
        }
    }

    private func settingLabel(_ title: String, detail: String, icon: String, color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(color == DynamacPalette.cobalt && style != .liquidLight ? DynamacPalette.cobaltInkOnDark : color)
                .frame(width: 32, height: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13, weight: .medium))
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }
}
