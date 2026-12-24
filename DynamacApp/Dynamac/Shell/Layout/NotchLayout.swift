//
//  NotchLayout.swift
//  Dynamac — fixed geometry shared by the notch shell.
//
//  The open notch has one footprint for every tab, and the hosting window is a
//  fixed size slightly larger than that footprint. The window is never resized to
//  fit content; the SwiftUI shell clips inside it.
//

import CoreGraphics

/// Padding reserved around the open notch for its shadow.
let shadowPadding: CGFloat = 20

/// Single open footprint for every tab. Tall enough for the Intent focus grid
/// without vertical centering (which would clip the header).
let openNotchSize: CGSize = .init(width: 760, height: 268)

/// Every tab shares the same footprint.
let openNotchSizeShelf: CGSize = openNotchSize

@MainActor
func openNotchSize(for view: NotchViews) -> CGSize {
    _ = view
    return openNotchSize
}

/// Fixed size of the hosting panel.
let windowSize: CGSize = .init(
    width: openNotchSize.width,
    height: openNotchSize.height + shadowPadding + 80
)

/// Shape corner radii for the open and closed notch.
let cornerRadiusInsets: (opened: (top: CGFloat, bottom: CGFloat), closed: (top: CGFloat, bottom: CGFloat)) = (
    opened: (top: 19, bottom: 24),
    closed: (top: 6, bottom: 14)
)

enum NowPlayingLayout {
    /// Album art edge for the compact Bauhaus column.
    static let artEdge: CGFloat = 96
    /// Slightly smaller when the camera preview is also open.
    static let artEdgeCompact: CGFloat = 88
    /// Controls and timeline column (music band only; does not affect the agents column).
    static let controlsMaxWidth: CGFloat = 210
    /// Full-height agents glass column. Locked: do not change for music tweaks.
    static let agentsWidth: CGFloat = 248
    /// 8 pt-aligned gap between the music band and the agents column.
    static let columnGap: CGFloat = 16
    /// Outer content inset from the open chrome.
    static let contentInset: CGFloat = 10
}

enum MusicPlayerImageSizes {
    static let cornerRadiusInset: (opened: CGFloat, closed: CGFloat) = (opened: 14, closed: 4)
    static let size = (
        opened: CGSize(width: NowPlayingLayout.artEdge, height: NowPlayingLayout.artEdge),
        closed: CGSize(width: 20, height: 20)
    )
}
