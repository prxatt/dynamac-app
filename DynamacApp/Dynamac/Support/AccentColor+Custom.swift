import AppKit
import Defaults
import SwiftUI

extension NSColor {
    /// The user's custom accent when enabled and readable, otherwise the system accent.
    /// Evaluated on every access so a settings change shows up immediately.
    static var effectiveAccent: NSColor {
        guard Defaults[.useCustomAccentColor],
              let data = Defaults[.customAccentColorData],
              let custom = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data)
        else { return .controlAccentColor }
        return custom
    }
}

extension Color {
    static var effectiveAccent: Color {
        Color(nsColor: NSColor.effectiveAccent)
    }
}
