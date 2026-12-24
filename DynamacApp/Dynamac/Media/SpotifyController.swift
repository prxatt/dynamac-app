import AppKit
import Foundation

/// Spotify through AppleScript. Artwork arrives as a URL and is downloaded once per URL.
@MainActor
final class SpotifyController: ScriptedPlayerController {
    private var artworkURL: String?
    private var downloadedURL: String?

    init() {
        super.init(bundleID: "com.spotify.client", appName: "Spotify",
                   notificationName: "com.spotify.client.PlaybackStateChanged", settleDelay: .milliseconds(25))
    }

    override func readScript() -> String {
        """
        tell application id "com.spotify.client"
            try
                if player state is stopped then error "stopped"
                set track_ to current track
                return {(player state is playing), name of track_, artist of track_, album of track_, player position, duration of track_, shuffling, repeating, sound volume, artwork url of track_}
            on error
                return {false, "", "", "", 0, 0, false, false, 0, ""}
            end try
        end tell
        """
    }

    override func parse(_ items: [NSAppleEventDescriptor], previous: PlaybackState, now: Date) -> PlaybackState? {
        guard items.count >= 10 else { return nil }
        var state = previous
        state.isPlaying = items[0].booleanValue
        state.title = items[1].stringValue ?? ""
        state.artist = items[2].stringValue ?? ""
        state.album = items[3].stringValue ?? ""
        state.currentTime = items[4].numericValue ?? 0
        state.duration = Self.seconds(fromMilliseconds: items[5].numericValue ?? 0)
        state.isShuffled = items[6].booleanValue
        state.repeatMode = items[7].booleanValue ? .all : .off
        state.volume = min(1, max(0, (items[8].numericValue ?? 0) / 100))
        state.playbackRate = 1
        state.lastUpdated = now
        artworkURL = items[9].stringValue
        if !previous.hasSameTrack(as: state) { state.artwork = nil; downloadedURL = nil }
        return state
    }

    /// Spotify reports the track length in milliseconds.
    static func seconds(fromMilliseconds value: Double) -> Double {
        value.isFinite ? max(0, value) / 1000 : 0
    }

    override func didRead(_ state: PlaybackState) {
        guard let text = artworkURL, !text.isEmpty, text != downloadedURL, let url = URL(string: text) else { return }
        downloadedURL = text
        let requested = state
        Task { [weak self] in
            guard let data = try? await ImageService.shared.fetchImageData(from: url) else {
                self?.downloadedURL = nil
                return
            }
            guard let self, let merged = self.stateBox.value.mergingArtwork(data, requestedFor: requested) else { return }
            self.stateBox.value = merged
        }
    }

    override func toggleShuffle() async {
        await command("set shuffling to (not shuffling)")
    }

    /// Spotify only knows on/off for repeat.
    override func toggleRepeat() async {
        await command("set repeating to (not repeating)")
    }
}
