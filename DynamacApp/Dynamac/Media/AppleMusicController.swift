import AppKit
import Foundation

/// Apple Music through AppleScript. One round trip returns every field except the artwork bytes,
/// which are fetched once per track.
@MainActor
final class AppleMusicController: ScriptedPlayerController {
    override var supportsFavorite: Bool { true }

    private var artworkTrackKey = ""

    init() {
        super.init(bundleID: "com.apple.Music", appName: "Music",
                   notificationName: "com.apple.Music.playerInfo", settleDelay: .milliseconds(150))
    }

    override func readScript() -> String {
        """
        tell application id "com.apple.Music"
            try
                set playerMode to player state
                if playerMode is stopped then error "stopped"
                set track_ to current track
                set favoriteFlag to false
                try
                    set favoriteFlag to favorited of track_
                on error
                    try
                        set favoriteFlag to loved of track_
                    end try
                end try
                return {(playerMode is playing), name of track_, artist of track_, album of track_, player position, duration of track_, shuffle enabled, (song repeat as text), sound volume, favoriteFlag}
            on error
                return {false, "", "", "", 0, 0, false, "off", 0, false}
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
        state.duration = items[5].numericValue ?? 0
        state.isShuffled = items[6].booleanValue
        state.repeatMode = Self.repeatMode(from: items[7])
        state.volume = min(1, max(0, (items[8].numericValue ?? 0) / 100))
        state.isFavorite = items[9].booleanValue
        state.playbackRate = 1
        state.lastUpdated = now
        if !previous.hasSameTrack(as: state) { state.artwork = nil }
        return state
    }

    /// The scripting dictionary says "off", "one" or "all"; tolerate the numeric 1/2/3 form as well.
    static func repeatMode(from item: NSAppleEventDescriptor) -> RepeatMode {
        if let text = item.stringValue?.lowercased() {
            switch text {
            case "one": return .one
            case "all": return .all
            case "off": return .off
            default: break
            }
        }
        if let raw = item.numericValue, let mode = RepeatMode(rawValue: Int(raw)) { return mode }
        return .off
    }

    override func didRead(_ state: PlaybackState) {
        let key = [state.title, state.artist, state.album].joined(separator: "\u{1F}")
        guard !state.title.isEmpty, state.artwork == nil, key != artworkTrackKey else { return }
        artworkTrackKey = key
        let requested = state
        Task { [weak self] in
            guard let self else { return }
            let script = """
            tell application id "com.apple.Music"
                try
                    return raw data of artwork 1 of current track
                on error
                    return ""
                end try
            end tell
            """
            guard let data = try? await AppleScriptHelper.executeIfRunning(bundleID: self.bundleID, script)?.data,
                  !data.isEmpty,
                  let merged = self.stateBox.value.mergingArtwork(data, requestedFor: requested)
            else { return }
            self.stateBox.value = merged
        }
    }

    override func toggleShuffle() async {
        await command("set shuffle enabled to (not shuffle enabled)")
    }

    override func toggleRepeat() async {
        let next: String
        switch stateBox.value.repeatMode {
        case .off: next = "all"
        case .all: next = "one"
        case .one: next = "off"
        }
        await command("set song repeat to \(next)")
    }

    override func setFavorite(_ favorite: Bool) async {
        await command(Self.favoriteStatement(favorite))
    }

    /// The flag is interpolated as a literal `true` / `false`. Current Music calls the property
    /// "favorited"; older versions call it "loved".
    static func favoriteStatement(_ favorite: Bool) -> String {
        let flag = favorite ? "true" : "false"
        return """
        try
            set favorited of current track to \(flag)
        on error
            set loved of current track to \(flag)
        end try
        """
    }
}
