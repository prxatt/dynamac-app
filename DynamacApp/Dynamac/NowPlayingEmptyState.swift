import Foundation

/// The last track that actually played, kept so a quiet moment can say where you left off.
struct LastPlayedTrack: Equatable, Codable {
    var title: String
    var artist: String
}

enum LastPlayedStore {
    private static let key = "nowPlayingLastPlayed"

    static func save(title: String, artist: String, defaults: UserDefaults = .standard) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title.count <= 200 else { return }
        let value = LastPlayedTrack(title: title, artist: artist.trimmingCharacters(in: .whitespacesAndNewlines))
        guard load(defaults: defaults) != value, let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }

    static func load(defaults: UserDefaults = .standard) -> LastPlayedTrack? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(LastPlayedTrack.self, from: $0) }
    }
}

/// What Now Playing says when nothing is playing. It names the player that is open and, when
/// known, the last track, and never claims a queue or a track it cannot know.
struct NowPlayingEmptyState: Equatable {
    enum Player: Equatable { case spotify, appleMusic }

    var title: String
    var detail: String
    /// A remembered track reads quieter than an instruction.
    var isMemory: Bool

    static func make(openPlayers: Set<Player>, last: LastPlayedTrack?) -> Self {
        let name = openPlayers.contains(.spotify) ? "Spotify" : openPlayers.contains(.appleMusic) ? "Music" : nil
        if let last {
            let detail = last.artist.isEmpty ? "Last played" : "Last played · \(last.artist)"
            return Self(title: last.title, detail: detail, isMemory: true)
        }
        if let name { return Self(title: "\(name) is ready", detail: "Press play in \(name)", isMemory: false) }
        return Self(title: "Play something", detail: "Open Spotify or Music", isMemory: false)
    }
}
