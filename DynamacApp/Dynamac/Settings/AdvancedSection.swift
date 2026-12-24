import Foundation

/// Pages inside Settings > Advanced, in display order.
enum AdvancedSection: String, CaseIterable, Identifiable {
    case notch = "Notch & gestures"
    case appearance = "Appearance details"
    case media = "Media"
    case planning = "Planning details"
    case huds = "HUDs"
    case sharing = "Sharing"
    case shortcuts = "Shortcuts"
    case troubleshooting = "Troubleshooting"

    var id: String { rawValue }
}
