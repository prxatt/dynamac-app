//
//  MusicPlayerView.swift
//  Dynamac — album art beside the controls column.
//

import SwiftUI

struct MusicPlayerView: View {
    @EnvironmentObject var vm: DynamacViewModel
    let albumArtNamespace: Namespace.ID

    var compact = false
    /// When the agents column is absent, the controls use the spare width.
    var fullBleed = false
    var lyricSlot: LyricSlot = .full

    private var artEdge: CGFloat {
        compact ? NowPlayingLayout.artEdgeCompact : NowPlayingLayout.artEdge
    }

    private var controlsCap: CGFloat {
        fullBleed ? 420 : NowPlayingLayout.controlsMaxWidth
    }

    var body: some View {
        // Flat on the open chrome: no card or glass behind the music itself.
        HStack(alignment: .center, spacing: 14) {
            AlbumArtView(vm: vm, albumArtNamespace: albumArtNamespace, maxEdge: artEdge)

            MusicControlsView(controlsMaxWidth: controlsCap, lyricSlot: lyricSlot)
                .frame(maxWidth: controlsCap, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}
