import SwiftUI

/// Shared geometry for every collapsed-notch wing (focus, status, music).
/// The notch's bottom corners curve inward, so content hugs the outer edge only
/// after this inset; a wing must also be wide enough for its widest content.
enum ClosedWingMetrics {
    /// Clear of the bottom-corner curve (radius 14) with a small safety margin.
    static let outerInset: CGFloat = 14
    /// Gap between wing content and the physical notch.
    static let innerPad: CGFloat = 6
    /// Widest content: battery glyph + three digits, or a six-character time.
    static let wingWidth: CGFloat = 68
}
