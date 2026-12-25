import Defaults
import SwiftUI

/// The aura that fills the whole Now Playing tab when it has the stage (no agents column, no camera).
/// It lives behind the header too, so the tab reads as one surface.
struct NowPlayingStageBackdrop: View {
    @EnvironmentObject private var vm: DynamacViewModel
    @ObservedObject private var musicManager = MusicManager.shared
    @ObservedObject private var agents = AgentsStatusBoard.shared
    @ObservedObject private var coordinator = DynamacViewCoordinator.shared
    @ObservedObject private var takeover = TakeoverController.shared
    @Default(.nowPlayingOnly) private var foldedAgents
    @Default(.agentsAlwaysVisible) private var agentsAlwaysVisible
    private var nowPlayingOnly: Bool { foldedAgents && !agentsAlwaysVisible }
    @Default(.playerColorTinting) private var colorTinting
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The same rule the Home tab uses to decide on the stage.
    static func hasStage(nowPlayingOnly: Bool, agentCount: Int) -> Bool { nowPlayingOnly || agentCount == 0 }

    var body: some View {
        if vm.notchState == .open, !takeover.isActive, coordinator.currentView == .home, colorTinting, !reduceTransparency,
           !musicManager.songTitle.isEmpty,
           Self.hasStage(nowPlayingOnly: nowPlayingOnly, agentCount: agents.displayAgents.count) {
            AlbumAura(
                palette: musicManager.albumPalette,
                seed: musicManager.songTitle + "\u{1F}" + musicManager.artistName,
                duration: musicManager.songDuration,
                playing: musicManager.isPlaying,
                animated: true
            )
            .opacity(musicManager.isPlaying ? 0.85 : 0.6)
            .transition(.opacity)
            .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: musicManager.isPlaying)
        }
    }
}
