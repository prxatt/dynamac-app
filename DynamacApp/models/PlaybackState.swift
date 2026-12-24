import Foundation

/// Repeat setting as reported by the media sources (1 off, 2 one, 3 all).
enum RepeatMode: Int, Codable {
    case off = 1
    case one = 2
    case all = 3
}

/// Snapshot of what the active player is doing, anchored to `lastUpdated` so the
/// position can be extrapolated between updates.
struct PlaybackState: Equatable {
    var bundleIdentifier: String
    var isPlaying: Bool = false
    var title: String = ""
    var artist: String = ""
    var album: String = ""
    var currentTime: Double = 0
    var duration: Double = 0
    var playbackRate: Double = 1
    var isShuffled: Bool = false
    var repeatMode: RepeatMode = .off
    var lastUpdated: Date = .distantPast
    var artwork: Data? = nil
    var volume: Double = 0.5
    var isFavorite: Bool = false
}

extension PlaybackState {
    /// A single bounded clock for both streaming updates and the visible progress bar.
    static func position(currentTime: Double, duration: Double, rate: Double,
                         isPlaying: Bool, updatedAt: Date, at date: Date) -> Double {
        guard duration.isFinite, duration > 0 else { return 0 }
        let base = currentTime.isFinite ? max(0, currentTime) : 0
        let delta = updatedAt == .distantPast ? 0 : max(0, date.timeIntervalSince(updatedAt))
        let speed = rate.isFinite ? max(0, rate) : 0
        let estimated = base + (isPlaying ? delta * speed : 0)
        return min(duration, estimated.isFinite ? estimated : base)
    }

    func position(at date: Date) -> Double {
        Self.position(currentTime: currentTime, duration: duration, rate: playbackRate,
                      isPlaying: isPlaying, updatedAt: lastUpdated, at: date)
    }

    func hasSameTrack(as other: PlaybackState) -> Bool {
        bundleIdentifier == other.bundleIdentifier && title == other.title
            && artist == other.artist && album == other.album
    }

    /// Artwork completes independently of playback; it must never restore an older snapshot.
    func mergingArtwork(_ data: Data, requestedFor track: PlaybackState) -> PlaybackState? {
        guard hasSameTrack(as: track) else { return nil }
        var updated = self
        updated.artwork = data
        return updated
    }

    func applying(_ update: NowPlayingUpdate, at now: Date = Date()) -> PlaybackState {
        let p = update.payload
        let isDiff = update.diff == true
        var result = isDiff ? self : PlaybackState(bundleIdentifier: "")
        let source = p.parentApplicationBundleIdentifier ?? p.bundleIdentifier
        let trackChanged = isDiff && (
            p.title.map { $0 != title } == true || p.artist.map { $0 != artist } == true
                || source.map { $0 != bundleIdentifier } == true
        )
        if trackChanged {
            result.currentTime = 0
            result.duration = 0
            result.artwork = nil
            result.isFavorite = false
            result.title = ""
            result.artist = ""
            result.album = ""
            result.lastUpdated = now
        }
        if let title = p.title { result.title = title }
        if let artist = p.artist { result.artist = artist }
        if let album = p.album { result.album = album }
        if let source { result.bundleIdentifier = source }
        if let duration = p.duration { result.duration = Self.nonnegative(duration) }
        let anchor = p.timestamp.flatMap(Self.parseTimestamp) ?? now
        if let elapsed = p.elapsedTime {
            result.currentTime = Self.nonnegative(elapsed)
            result.lastUpdated = anchor
        } else if isDiff && !trackChanged &&
                    (p.timestamp != nil || p.playing != nil || p.playbackRate != nil) {
            result.currentTime = position(at: anchor)
            result.lastUpdated = anchor
        } else if !isDiff {
            result.lastUpdated = anchor
        }
        if let rate = p.playbackRate { result.playbackRate = Self.nonnegative(rate) }
        if let playing = p.playing { result.isPlaying = playing }
        if let shuffle = p.shuffleMode { result.isShuffled = shuffle != 1 }
        if let repeatMode = p.repeatMode { result.repeatMode = RepeatMode(rawValue: repeatMode) ?? .off }
        if let artwork = p.artworkData {
            result.artwork = Data(base64Encoded: artwork.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        if let volume = p.volume { result.volume = min(1, Self.nonnegative(volume)) }
        if result.duration > 0 { result.currentTime = min(result.currentTime, result.duration) }
        return result
    }

    private static func nonnegative(_ value: Double) -> Double {
        value.isFinite ? max(0, value) : 0
    }

    private static func parseTimestamp(_ string: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: string) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: string)
    }
}

struct NowPlayingUpdate: Codable {
    let payload: NowPlayingPayload
    let diff: Bool?
}

struct NowPlayingPayload: Codable {
    let title: String?
    let artist: String?
    let album: String?
    let duration: Double?
    let elapsedTime: Double?
    let shuffleMode: Int?
    let repeatMode: Int?
    let artworkData: String?
    let timestamp: String?
    let playbackRate: Double?
    let playing: Bool?
    let parentApplicationBundleIdentifier: String?
    let bundleIdentifier: String?
    let volume: Double?
}
