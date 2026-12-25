//
//  NotchHomeView.swift
//  Dynamac — the Home tab: Now Playing, optional camera, optional agents column.
//

import Defaults
import SwiftUI

struct NotchHomeView: View {
    @EnvironmentObject var vm: DynamacViewModel
    let albumArtNamespace: Namespace.ID

    @ObservedObject private var musicManager = MusicManager.shared
    @ObservedObject private var agents = AgentsStatusBoard.shared
    @ObservedObject private var webcamManager = WebcamManager.shared
    @ObservedObject private var takeover = TakeoverController.shared
    @Default(.dynamacGlassStyle) private var glassStyle
    @Default(.nowPlayingOnly) private var foldedAgents
    @Default(.agentsAlwaysVisible) private var agentsAlwaysVisible
    private var nowPlayingOnly: Bool { foldedAgents && !agentsAlwaysVisible }
    @Default(.playerColorTinting) private var colorTinting
    @Default(.showMirror) private var showMirror
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The agents column appears only when an agent app is open; otherwise Now Playing
    /// goes full-bleed.
    private var showAgents: Bool {
        !agents.displayAgents.isEmpty && !nowPlayingOnly
    }

    private var showCamera: Bool {
        showMirror && webcamManager.cameraAvailable && vm.isCameraExpanded
    }

    /// With no agents column and no camera, Now Playing takes the whole tab: no card, one surface.
    private var hasStage: Bool {
        NowPlayingStageBackdrop.hasStage(nowPlayingOnly: nowPlayingOnly, agentCount: agents.displayAgents.count) && !showCamera
    }

    var body: some View {
        if hasStage {
            NowPlayingStageView(albumArtNamespace: albumArtNamespace)
                .transition(.opacity)
                .onAppear { agents.startPolling() }
        } else {
            splitLayout
        }
    }

    private var splitLayout: some View {
        HStack(alignment: .center, spacing: NowPlayingLayout.columnGap) {
            nowPlayingCard

            if showCamera {
                CameraPreviewView(webcamManager: webcamManager)
                    .frame(width: 96, height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if showAgents {
                HomeAgentsTasksPanel()
                    .frame(width: NowPlayingLayout.agentsWidth)
                    .frame(maxHeight: .infinity)
                    .layoutPriority(2)
                    .zIndex(2)
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .padding(.horizontal, NowPlayingLayout.contentInset)
        .padding(.vertical, 8)
        .transition(.opacity)
        .animation(.smooth(duration: 0.28), value: showAgents)
        .animation(.smooth(duration: 0.28), value: agents.displayAgents.map(\.id))
        .onAppear { agents.startPolling() }
    }

    // MARK: Now Playing card

    private var nowPlayingCard: some View {
        // The card shows as much as fits, dropping the least important first: the full
        // lyric line, then the live meeting strip, then the lyric altogether.
        ViewThatFits(in: .vertical) {
            cardContent(lyric: .full, strip: true)
            cardContent(lyric: .compact, strip: true)
            cardContent(lyric: .compact, strip: false)
            cardContent(lyric: .none, strip: false)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .center)
        .padding(10)
        .overlay(alignment: .bottomTrailing) {
            if !musicManager.songTitle.isEmpty { TakeoverEntryButton().padding(.trailing, 8).padding(.bottom, 8) }
        }
        // The aura sits inside the card's own rounded shape, so no colour spills past it.
        .background { cardAura }
        .background(RoundedRectangle(cornerRadius: 12).fill(DynamacChrome.cardFill(for: glassStyle)))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(DynamacChrome.cardStroke(for: glassStyle), lineWidth: 0.7)
        )
        .layoutPriority(1)
    }

    private func cardContent(lyric: LyricSlot, strip: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            MusicPlayerView(
                albumArtNamespace: albumArtNamespace,
                compact: showCamera,
                fullBleed: !showAgents,
                lyricSlot: lyric
            )
            .frame(maxWidth: .infinity, alignment: .leading)

            if strip {
                IntentLiveStrip()
                    .animation(.smooth(duration: 0.28), value: IntentPlanBoard.shared.focusPhase)
                    .animation(.smooth(duration: 0.28), value: IntentPlanBoard.shared.liveEvent?.id)
            }
        }
    }

    @ViewBuilder
    private var cardAura: some View {
        if colorTinting && !reduceTransparency && !musicManager.songTitle.isEmpty {
            AlbumAura(
                palette: musicManager.albumPalette,
                seed: musicManager.songTitle + "\u{1F}" + musicManager.artistName,
                duration: musicManager.songDuration,
                playing: musicManager.isPlaying,
                animated: vm.notchState == .open && !takeover.isActive,
                scrim: 0.16
            )
            .opacity(musicManager.isPlaying ? 0.8 : 0.55)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .animation(reduceMotion ? nil : .smooth(duration: 0.6), value: musicManager.isPlaying)
        }
    }
}
