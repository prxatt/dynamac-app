import Foundation

/// Turns the loosely shaped JSON of the YouTube Music API server into `PlaybackState` fields.
/// Fields may sit at the top level, inside `song`, or inside `data`; numbers may be ints or doubles.
enum YouTubeMusicMapper {
    /// Merges `object` (a `/song` response or a WebSocket message) into `state`.
    /// Missing fields leave the old value alone. `now` becomes the clock anchor.
    static func merge(_ object: [String: Any], into state: PlaybackState, now: Date) -> PlaybackState {
        var result = state
        let song = (object["song"] as? [String: Any]) ?? [:]
        let data = (object["data"] as? [String: Any]) ?? [:]
        let layers = [song, data, object]
        func value(_ keys: String...) -> Any? {
            for layer in layers { for key in keys { if let found = layer[key], !(found is NSNull) { return found } } }
            return nil
        }

        var contentChanged = false
        if let title = (value("title") as? String) ?? (value("alternativeTitle") as? String), title != result.title {
            result.title = title
            contentChanged = true
        }
        if let artist = value("artist") as? String, artist != result.artist { result.artist = artist; contentChanged = true }
        if let album = value("album") as? String, album != result.album { result.album = album; contentChanged = true }
        if contentChanged {
            result.artwork = nil
            result.isFavorite = false
            result.currentTime = 0
            result.duration = 0
        }
        if let duration = number(value("songDuration", "duration")) { result.duration = max(0, duration) }

        if let paused = bool(value("isPaused")) { result.isPlaying = !paused }
        else if let playing = bool(value("isPlaying")) { result.isPlaying = playing }

        if let position = number(value("elapsedSeconds", "position", "elapsedTime")) {
            result.currentTime = max(0, position)
            result.lastUpdated = now
        } else if contentChanged {
            result.lastUpdated = now
        }
        if let level = number(value("volume")) { result.volume = min(1, max(0, level / 100)) }
        if let mode = repeatMode(value("repeatMode", "repeat")) { result.repeatMode = mode }
        if let shuffle = bool(value("isShuffled", "shuffle")) { result.isShuffled = shuffle }
        result.playbackRate = 1
        if result.duration > 0 { result.currentTime = min(result.currentTime, result.duration) }
        return result
    }

    static func imageSource(in object: [String: Any]) -> URL? {
        let song = (object["song"] as? [String: Any]) ?? [:]
        let text = (song["imageSrc"] as? String) ?? (object["imageSrc"] as? String)
        return text.flatMap(URL.init(string:))
    }

    static func number(_ value: Any?) -> Double? {
        switch value {
        case let number as NSNumber where CFGetTypeID(number) != CFBooleanGetTypeID(): return number.doubleValue
        case let text as String: return Double(text)
        default: return nil
        }
    }

    static func bool(_ value: Any?) -> Bool? {
        switch value {
        case let flag as Bool: return flag
        case let number as NSNumber: return number.boolValue
        default: return nil
        }
    }

    /// Strings are NONE / ALL / ONE. Integers are 0 none, 1 all, 2 one.
    static func repeatMode(_ value: Any?) -> RepeatMode? {
        if let text = value as? String {
            switch text.uppercased() {
            case "NONE", "OFF": return .off
            case "ALL": return .all
            case "ONE": return .one
            default: return nil
            }
        }
        if let raw = number(value) {
            switch Int(raw) {
            case 0: return .off
            case 1: return .all
            case 2: return .one
            default: return nil
            }
        }
        return nil
    }

    static func likeState(_ object: [String: Any]) -> Bool {
        (object["state"] as? String)?.uppercased() == "LIKE"
    }
}

/// Reconnect delays: 1 s, doubling, capped at 60 s.
struct ReconnectBackoff {
    private(set) var attempt = 0

    mutating func nextDelay() -> Double {
        defer { attempt += 1 }
        return min(60, pow(2, Double(min(attempt, 6))))
    }

    mutating func reset() { attempt = 0 }
}
