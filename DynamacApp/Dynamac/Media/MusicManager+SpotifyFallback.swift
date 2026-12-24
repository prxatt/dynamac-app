import AppKit
import Defaults
import Foundation

// DynaMac-original Spotify broken-metadata fallback, carried over from the previous manager.
extension MusicManager {
    static let placeholderTitle = "i'm handsome"
    static let placeholderArtist = "me"
    static let metadataFailureThreshold = 3

    /// Broken Spotify AppleScript metadata: explicit unknowns or still on launch placeholders.
    static func isBrokenSpotifyMetadata(title: String, artist: String) -> Bool {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let a = artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if t.isEmpty && a.isEmpty { return true }
        if t == "unknown" && a == "unknown" { return true }
        if t == placeholderTitle && a == placeholderArtist { return true }
        return false
    }

    @MainActor
    static func shouldProbeSpotifyFallback(activeController: (any MediaController)?) -> Bool {
        let preferred = Defaults[.mediaController]
        return preferred == .spotify
            || activeController is SpotifyController
            || (activeController is AppleMusicController && preferred != .appleMusic)
    }

    static func isSpotifyRunning() -> Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == "com.spotify.client" }
    }

    /// Spotify AppleScript breaks when Automation is revoked after reinstall; MediaRemote still works.
    @MainActor
    func scheduleMetadataFallbackProbe() {
        metadataFallbackTask?.cancel()
        metadataFallbackTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.0))
            self?.applyMetadataFallbackIfNeeded()
        }
    }

    @MainActor
    func applyMetadataFallbackIfNeeded() {
        guard !isNowPlayingDeprecated else { return }
        guard !didApplyMetadataFallback else { return }
        guard Self.isBrokenSpotifyMetadata(title: songTitle, artist: artistName) else { return }
        guard Self.isSpotifyRunning() else { return }
        guard Self.shouldProbeSpotifyFallback(activeController: activeController) else { return }

        controllerCancellables.removeAll()
        guard let nowPlaying = instantiateController(for: .nowPlaying) else { return }

        didApplyMetadataFallback = true
        metadataFailureStreak = 0
        NSLog("MusicManager: using Now Playing for Spotify metadata (Automation may need re-approval after reinstall)")
        setActiveController(nowPlaying)
    }

    /// Counts consecutive broken playing updates and schedules the probe after the third.
    @MainActor
    func trackMetadataHealth(of state: PlaybackState) {
        if state.isPlaying,
           Self.isSpotifyRunning(),
           Self.shouldProbeSpotifyFallback(activeController: activeController),
           Self.isBrokenSpotifyMetadata(title: state.title, artist: state.artist)
        {
            metadataFailureStreak += 1
            if metadataFailureStreak >= Self.metadataFailureThreshold {
                scheduleMetadataFallbackProbe()
            }
        } else if !Self.isBrokenSpotifyMetadata(title: state.title, artist: state.artist) {
            metadataFailureStreak = 0
        }
    }
}
