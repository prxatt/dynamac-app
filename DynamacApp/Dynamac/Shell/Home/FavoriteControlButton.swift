//
//  FavoriteControlButton.swift
//  Dynamac — heart button for the current track.
//

import Defaults
import SwiftUI

struct FavoriteControlButton: View {
    @ObservedObject private var musicManager: MusicManager = .shared
    @Default(.dynamacGlassStyle) private var glassStyle

    private var isFavorite: Bool { musicManager.isFavoriteTrack }
    private var canFavorite: Bool { musicManager.canFavoriteTrack }

    var body: some View {
        HoverButton(
            icon: isFavorite ? "heart.fill" : "heart",
            iconColor: isFavorite ? .red : DynamacChrome.controlIcon(for: glassStyle),
            scale: .small
        ) {
            musicManager.toggleFavoriteTrack()
        }
        .opacity(canFavorite ? 1 : 0.35)
        .disabled(!canFavorite)
        .accessibilityLabel(musicManager.isFavoriteTrack ? "Remove from favorites" : "Add to favorites")
    }
}
