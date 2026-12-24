import SwiftUI

/// Accent ink for selection and small symbols: plain cobalt on light glass, the lighter cobalt on dark surfaces.
enum SettingsInk {
    static func accent(for style: DynamacGlassStyle) -> Color {
        style == .liquidLight ? DynamacPalette.cobalt : DynamacPalette.cobaltInkOnDark
    }

    /// Brand colours that would vanish on dark glass use the light cobalt ink instead.
    static func symbol(_ color: Color, for style: DynamacGlassStyle) -> Color {
        color == DynamacPalette.cobalt && style != .liquidLight ? DynamacPalette.cobaltInkOnDark : color
    }
}
