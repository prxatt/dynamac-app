import Defaults
import SwiftUI

struct MediaSettings: View {
    @ObservedObject private var coordinator = DynamacViewCoordinator.shared
    @Default(.mediaController) private var controller
    @Default(.enableSneakPeek) private var sneakPeek
    @Default(.sneakPeekStyles) private var sneakPeekStyle
    @Default(.waitInterval) private var inactivityTimeout
    @Default(.hideNotchOption) private var fullScreenBehavior
    @Default(.enableLyrics) private var lyrics
    @Default(.lyricsOfferHidden) private var lyricsOfferHidden
    @Default(.agentsAlwaysVisible) private var agentsAlwaysVisible

    private var nowPlayingDeprecated: Bool { MusicManager.shared.isNowPlayingDeprecated }

    private var sourceChoices: [MediaControllerType] {
        nowPlayingDeprecated ? MediaControllerType.allCases.filter { $0 != .nowPlaying } : MediaControllerType.allCases
    }

    var body: some View {
        SettingsPage {
            VStack(alignment: .leading, spacing: 8) {
                SettingsGroupTitle("Music source")
                SettingsCard {
                    SettingsPickerRow(title: "Music source", selection: $controller) {
                        ForEach(sourceChoices) { Text($0.rawValue).tag($0) }
                    }
                }
                sourceFootnote
            }
            SettingsGroup(title: "Live activity") {
                SettingsToggleRow("Show music live activity", isOn: $coordinator.musicLiveActivityEnabled)
                Divider()
                SettingsToggleRow("Sneak peek on playback changes", isOn: $sneakPeek)
                Divider()
                SettingsPickerRow(title: "Sneak peek style", selection: $sneakPeekStyle) {
                    ForEach(SneakPeekStyle.allCases) { Text($0.rawValue).tag($0) }
                }
                Divider()
                HStack(spacing: 16) {
                    SettingsRowLabel(title: "Media inactivity timeout", detail: "How long the live activity stays after playback stops.")
                    Spacer(minLength: 16)
                    Text("\(Int(inactivityTimeout)) s").font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Stepper("Media inactivity timeout", value: $inactivityTimeout, in: 0...10, step: 1)
                        .labelsHidden()
                        .accessibilityValue("\(Int(inactivityTimeout)) seconds")
                }
                Divider()
                SettingsPickerRow(title: "Full screen behavior", badge: "Beta", selection: $fullScreenBehavior) {
                    Text("Hide for all apps").tag(HideNotchOption.always)
                    Text("Hide for the media app only").tag(HideNotchOption.nowPlayingOnly)
                    Text("Never hide").tag(HideNotchOption.never)
                }
            }
            SettingsGroup(
                title: "Media controls",
                footer: "Optional lyrics read local Music metadata, then send the track, artist, album and duration to LRCLIB, a community lyrics service."
            ) {
                MusicSlotConfigurationView()
                Divider()
                SettingsToggleRow("Show lyrics below artist name", badge: "Preview", isOn: $lyrics)
                Divider()
                SettingsToggleRow("Hide the “Show lyrics” suggestion on Now Playing", isOn: $lyricsOfferHidden)
                Divider()
                SettingsToggleRow("Always show agents", detail: "Keep the agents panel open beside Now Playing. Off: agents rest as orbs beside Settings until you click one.", isOn: $agentsAlwaysVisible)
            }
        }
        .onChange(of: controller) { NotificationCenter.default.post(name: .mediaControllerChanged, object: nil) }
    }

    @ViewBuilder private var sourceFootnote: some View {
        if nowPlayingDeprecated {
            VStack(alignment: .leading, spacing: 2) {
                SettingsFootnote("Now Playing is not available on this version of macOS. YouTube Music needs a third-party desktop client.")
                if let url = URL(string: "https://github.com/pear-devs/pear-desktop") {
                    Link("Get Pear Desktop", destination: url).font(.system(size: 11))
                }
            }
            .padding(.horizontal, 4)
        } else {
            SettingsFootnote("Now Playing works with every media app.").padding(.horizontal, 4)
        }
    }
}
