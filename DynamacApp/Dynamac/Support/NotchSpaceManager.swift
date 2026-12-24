import AppKit

/// Remembers which panels belong to the notch so stray ones can be found and removed.
@MainActor
final class NotchWindowBookkeeping {
    var windows: Set<NSWindow> = []
}

@MainActor
final class NotchSpaceManager {
    static let shared = NotchSpaceManager()

    let notchSpace = NotchWindowBookkeeping()

    private init() {}
}
