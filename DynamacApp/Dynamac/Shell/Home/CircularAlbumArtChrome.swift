//
//  CircularAlbumArtChrome.swift
//  Dynamac — shared rounded frame for album art in the closed and open notch.
//

import SwiftUI

extension View {
    /// Clips to a continuous 12 pt rounded rectangle with a hairline ring that reads on
    /// both dark and light glass.
    func circularAlbumArtChrome(glassStyle: DynamacGlassStyle) -> some View {
        let ring = glassStyle == .liquidLight
            ? Color.black.opacity(0.12)
            : Color.white.opacity(0.4)
        return self
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(ring, lineWidth: 1)
            )
    }
}
