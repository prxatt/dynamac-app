import AppKit
import SwiftUI

/// The icon of the installed app with this bundle id, or the system's generic
/// application icon when it is not installed.
func AppIcon(for bundleID: String) -> Image {
    let icon = AppIconAsNSImage(for: bundleID) ?? NSWorkspace.shared.icon(for: .applicationBundle)
    return Image(nsImage: icon)
}

/// Icon for an installed app, nil when no app has this bundle id. The result is a
/// private copy sized to 256 pt so callers never mutate the shared cached image.
func AppIconAsNSImage(for bundleID: String) -> NSImage? {
    guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
    let shared = NSWorkspace.shared.icon(forFile: appURL.path)
    guard let copy = shared.copy() as? NSImage else { return shared }
    copy.size = NSSize(width: 256, height: 256)
    return copy
}
