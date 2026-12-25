import Combine
import Defaults
import Foundation
import MacroVisionKit

/// Publishes, per display, whether the notch should hide because a space is in full screen.
@MainActor
final class FullscreenMediaDetector: ObservableObject {
    static let shared = FullscreenMediaDetector()

    /// Keyed by display UUID string. Displays that are not in full screen have no entry.
    @Published var fullscreenStatus: [String: Bool] = [:]

    private var watcher: Task<Void, Never>?

    private init() {
        watcher = Task { [weak self] in
            let changes = await FullScreenMonitor.shared.spaceChanges()
            for await spaces in changes {
                if Task.isCancelled { break }
                let snapshot = spaces.compactMap { space -> (display: String, apps: [String])? in
                    guard let display = space.screenUUID else { return nil }
                    return (display, space.runningApps)
                }
                await self?.rebuild(from: snapshot)
            }
        }
    }

    deinit {
        watcher?.cancel()
    }

    private func rebuild(from spaces: [(display: String, apps: [String])]) {
        let onlyForMusic = Defaults[.hideNotchOption] == .nowPlayingOnly
        let musicApp = MusicManager.shared.bundleIdentifier
        var next: [String: Bool] = [:]
        for space in spaces {
            if onlyForMusic, let musicApp {
                next[space.display] = space.apps.contains(musicApp)
            } else {
                next[space.display] = true
            }
        }
        fullscreenStatus = next
    }
}
