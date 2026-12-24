//
//  AlbumArtView.swift
//  Dynamac — the album art button on the Now Playing card.
//

import Defaults
import SwiftUI

struct AlbumArtView: View {
    @ObservedObject var vm: DynamacViewModel
    let albumArtNamespace: Namespace.ID
    var maxEdge: CGFloat = NowPlayingLayout.artEdge

    @ObservedObject private var musicManager = MusicManager.shared
    @Default(.dynamacGlassStyle) private var glassStyle

    /// A real cover (not the app-icon fallback) gets a small badge of the playing app.
    private var providerBundleID: String? {
        guard vm.notchState == .open, !musicManager.usingAppIconForArtwork else { return nil }
        return musicManager.bundleIdentifier
    }

    var body: some View {
        Button {
            musicManager.openMusicApp()
        } label: {
            art
        }
        .buttonStyle(.plain)
        .frame(width: maxEdge, height: maxEdge)
        .scaleEffect(musicManager.isPlaying ? 1 : 0.94)
        .animation(.smooth(duration: 0.25), value: musicManager.isPlaying)
        .accessibilityLabel("Open music app")
    }

    private var art: some View {
        Image(nsImage: musicManager.albumArt)
            .resizable()
            .aspectRatio(1, contentMode: .fill)
            .frame(width: maxEdge, height: maxEdge)
            .circularAlbumArtChrome(glassStyle: glassStyle)
            .shadow(color: .black.opacity(0.2), radius: 5, y: 3)
            .matchedGeometryEffect(id: "albumArt", in: albumArtNamespace)
            .overlay(alignment: .bottomTrailing) {
                if let providerBundleID {
                    AppIcon(for: providerBundleID)
                        .resizable()
                        .frame(width: 22, height: 22)
                        .clipShape(Circle())
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
                        .offset(x: 4, y: 4)
                        .accessibilityHidden(true)
                }
            }
    }
}
