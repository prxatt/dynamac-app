//
//  ClosedMusicWings.swift
//  Dynamac — closed-notch music live activity.
//
//  Left wing: album art, or the agent orb cluster when agents need attention.
//  Right wing: an agent glyph when one applies, else the spectrum or Lottie visualizer.
//  Between them the plug stands for the housing; it widens to 380 pt for the inline
//  music peek, which then carries the song and artist either side of the hardware.
//

import Defaults
import SwiftUI

struct ClosedMusicWings: View {
    let albumArtNamespace: Namespace.ID

    @EnvironmentObject private var vm: DynamacViewModel
    @ObservedObject private var coordinator = DynamacViewCoordinator.shared
    @ObservedObject private var musicManager = MusicManager.shared
    @ObservedObject private var agentsBoard = AgentsStatusBoard.shared
    @Default(.dynamacGlassStyle) private var glassStyle
    @Default(.useMusicVisualizer) private var useMusicVisualizer

    private var iconSize: CGFloat { max(0, vm.effectiveClosedNotchHeight - 14) }
    private var outerInset: CGFloat { cornerRadiusInsets.closed.bottom * 0.55 + 2 }
    private let innerPad: CGFloat = 6
    private var spectrumEdge: CGFloat { iconSize * 0.65 }

    private var isInlinePeek: Bool {
        coordinator.expandingView.show
            && coordinator.expandingView.type == .music
            && Defaults[.sneakPeekStyles] == .inline
    }

    private var centerWidth: CGFloat { isInlinePeek ? 380 : vm.closedNotchSize.width }

    /// Agents that matter now, most urgent first.
    private var activeAgents: [AgentStatusSnapshot] {
        agentsBoard.displayAgents
            .filter { $0.state == .needsYou || $0.state == .thinking || agentsBoard.hasUnviewedCompletion(for: $0) }
            .sorted { urgency($0) < urgency($1) }
    }

    private func urgency(_ agent: AgentStatusSnapshot) -> Int {
        switch agent.state {
        case .needsYou: 0
        case .thinking: 1
        default: 2
        }
    }

    private var attention: ClosedStatusPolicy.AgentKind? {
        if activeAgents.contains(where: { $0.state == .needsYou }) { return .needsYou }
        if activeAgents.contains(where: { $0.state != .thinking }) { return .resultReady }
        return nil
    }

    var body: some View {
        HStack(spacing: 0) {
            leftWing
            center
            rightWing
        }
        .frame(height: vm.effectiveClosedNotchHeight)
    }

    // MARK: Wings

    private var leftWing: some View {
        ZStack {
            if !activeAgents.isEmpty {
                AgentOrbCluster(snaps: activeAgents, limit: 2)
            } else {
                Image(nsImage: musicManager.albumArt)
                    .resizable()
                    .aspectRatio(CGSize(width: 1, height: 1), contentMode: .fill)
                    .frame(width: iconSize, height: iconSize)
                    .circularAlbumArtChrome(glassStyle: glassStyle)
                    .matchedGeometryEffect(id: "albumArt", in: albumArtNamespace)
                    .accessibilityLabel("Album art")
            }
        }
        .frame(width: iconSize, height: iconSize, alignment: .center)
        .frame(maxHeight: .infinity, alignment: .center)
        .padding(.leading, outerInset)
        .padding(.trailing, innerPad)
    }

    private var rightWing: some View {
        ZStack {
            if let attention {
                AgentAttentionGlyph(kind: attention)
            } else if useMusicVisualizer || Defaults[.selectedVisualizer] == nil {
                // Built in and drawn on this Mac. Only an animation the user adds themselves is ever fetched.
                AudioSpectrumView(isPlaying: .constant(musicManager.isPlaying))
                    .frame(width: min(iconSize, 28), height: min(spectrumEdge, 14))
                    .matchedGeometryEffect(id: "spectrum", in: albumArtNamespace)
                    .accessibilityHidden(true)
            } else {
                LottieAnimationContainer()
                    .frame(width: iconSize, height: iconSize)
            }
        }
        .frame(width: iconSize, height: iconSize, alignment: .center)
        .frame(maxHeight: .infinity, alignment: .center)
        .padding(.leading, innerPad)
        .padding(.trailing, outerInset)
    }

    // MARK: Centre

    private var center: some View {
        ZStack {
            PhysicalNotchPlug(width: centerWidth, height: vm.effectiveClosedNotchHeight)
            if isInlinePeek {
                inlineSongText
            }
        }
    }

    /// Song on the left of the hardware, artist on the right, so neither is hidden by it.
    private var inlineSongText: some View {
        let sideWidth = max(0, (centerWidth - vm.closedNotchSize.width) / 2 - 16)
        return HStack(spacing: 0) {
            Text(musicManager.songTitle)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: sideWidth, alignment: .trailing)
            // Stretches over the camera housing, never narrower than it.
            Color.clear.frame(minWidth: vm.closedNotchSize.width, maxHeight: 0)
            Text(musicManager.artistName)
                .truncationMode(.tail)
                .lineLimit(1)
                .frame(width: sideWidth, alignment: .leading)
        }
        .font(.system(size: min(12, max(9, vm.effectiveClosedNotchHeight - 12)), weight: .medium))
        .foregroundStyle(
            Defaults[.playerColorTinting]
                ? Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.6)
                : .gray
        )
        .frame(width: centerWidth)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(musicManager.songTitle), \(musicManager.artistName)")
    }
}
