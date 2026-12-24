//
//  Color+MinimumBrightness.swift
//  Dynamac — keeps tinted text legible on the notch's dark and light glass.
//

import AppKit
import SwiftUI

extension Color {
    /// Rescales the colour so its perceived luminance equals `factor` (clamped so no
    /// channel exceeds 1). A `factor` outside 0...1, or a colour that cannot be read
    /// as sRGB, returns the colour unchanged.
    func ensureMinimumBrightness(factor: CGFloat) -> Color {
        guard (0...1).contains(factor),
              let rgb = NSColor(self).usingColorSpace(.sRGB) else {
            return self
        }
        let red = rgb.redComponent
        let green = rgb.greenComponent
        let blue = rgb.blueComponent
        let luminance = 0.299 * red + 0.587 * green + 0.114 * blue

        guard luminance > 0.0001 else {
            return Color(.sRGB, red: factor, green: factor, blue: factor, opacity: rgb.alphaComponent)
        }
        let scale = factor / luminance
        return Color(
            .sRGB,
            red: min(1, red * scale),
            green: min(1, green * scale),
            blue: min(1, blue * scale),
            opacity: rgb.alphaComponent
        )
    }
}
