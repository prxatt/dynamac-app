import AppKit
import Defaults
import Foundation

// DynaMac-original lyrics lookup, carried over from the previous manager unchanged in behaviour.
extension MusicManager {
    enum LyricsStatus { case idle, loading, found, notFound, unavailable, failed }

    // MARK: - Lyrics
    @MainActor
    func refreshLyrics(bundleIdentifier: String?, title: String, artist: String, album: String, duration: Double) {
        let enabled = Defaults[.enableLyrics] && !title.isEmpty && !artist.isEmpty
        let key = [bundleIdentifier ?? "", title, artist, album, String(duration.isFinite ? max(0, duration).rounded() : 0), String(enabled)]
            .joined(separator: "\u{1F}")
        guard key != lyricsTrackKey else { return }
        lyricsTrackKey = key
        lyricsOffset = 0
        lyricsTask?.cancel()
        let requestID = UUID()
        lyricsRequestID = requestID
        currentLyrics = ""
        syncedLyrics = []
        isFetchingLyrics = enabled
        lyricsStatus = enabled ? .loading : .idle
        guard enabled else { return }
        lyricsTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.lyricsRequestID == requestID { self.isFetchingLyrics = false }
            }
            // Local library metadata is not Apple's streaming lyrics API.
            if bundleIdentifier == "com.apple.Music",
               !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").isEmpty {
                let script = """
                tell application "Music"
                    if application "Music" is running then
                        if player state is in {playing, paused} then
                            try
                                return lyrics of current track
                            end try
                        end if
                    end if
                    return ""
                end tell
                """
                if let result = try? await AppleScriptHelper.execute(script),
                   let local = result.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !local.isEmpty {
                    guard !Task.isCancelled, self.lyricsRequestID == requestID else { return }
                    self.currentLyrics = String(local.prefix(200_000))
                    self.syncedLyrics = LyricsTimeline.parse(local)
                    return
                }
            }
            guard !Task.isCancelled, self.lyricsRequestID == requestID else { return }
            // A song heard a moment ago is answered from memory, instantly. Nothing is written to disk.
            let cacheKey = [title, artist, album, String(Int(duration.rounded()))].joined(separator: "\u{1F}")
            if let cached = Self.lyricCache[cacheKey] {
                self.syncedLyrics = LyricsTimeline.parse(cached.syncedLyrics ?? "")
                self.currentLyrics = String((cached.plainLyrics ?? cached.syncedLyrics ?? "").prefix(200_000))
                self.lyricsStatus = .found
                return
            }
            // Opt-in development provider. Commercial catalogue rights are NOT established.
            guard duration.isFinite, duration > 0, duration <= 86_400 else { self.lyricsStatus = .notFound; return }
            // A busy service is retried a few times with growing pauses; "no lyrics" is only said when it really answered no.
            var wait = 2.0
            for attempt in 0..<6 {
                let outcome = await Self.lookupLyrics(title: title, artist: artist, album: album, duration: duration)
                guard !Task.isCancelled, self.lyricsRequestID == requestID else { return }
                switch outcome {
                case .found(let result):
                    Self.remember(result, for: cacheKey)
                    let synced = result.syncedLyrics ?? ""
                    self.syncedLyrics = LyricsTimeline.parse(synced)
                    self.currentLyrics = String((result.plainLyrics ?? synced).prefix(200_000))
                    self.lyricsStatus = .found
                    return
                case .notFound:
                    self.lyricsStatus = .notFound
                    return
                case .unavailable:
                    self.lyricsStatus = .unavailable
                    self.isFetchingLyrics = false
                    guard attempt < 5 else { self.lyricsStatus = .failed; return }
                    try? await Task.sleep(for: .seconds(wait))
                    wait = min(wait * 2, 30)
                    guard !Task.isCancelled, self.lyricsRequestID == requestID else { return }
                    self.lyricsStatus = .loading
                }
            }
        }
    }

    private enum LyricsOutcome { case found(LyricsLookup), notFound, unavailable }

    /// The exact lookup, the lookup without the album (catalogues spell albums differently) and a search all go out
    /// at once, so the slowest no longer decides the wait. Their answers are then tried in that order, and a
    /// search result must pass `LyricsMatching`, so another song's words are never shown.
    private static func lookupLyrics(title: String, artist: String, album: String, duration: Double) async -> LyricsOutcome {
        let cleanTitle = LyricsMatching.searchTitle(title)
        let lead = LyricsMatching.leadArtist(artist)
        let raw: [URLQueryItem] = [.init(name: "track_name", value: title), .init(name: "artist_name", value: artist)]
        let clean: [URLQueryItem] = [.init(name: "track_name", value: cleanTitle), .init(name: "artist_name", value: lead)]
        let seconds = URLQueryItem(name: "duration", value: String(Int(duration.rounded())))
        // All of these go out together; the first that answers with a matching song wins, in this order.
        async let exact: LyricsResponse = album.isEmpty ? .empty : requestLyrics(path: "get", items: raw + [seconds, .init(name: "album_name", value: album)])
        async let loose: LyricsResponse = requestLyrics(path: "get", items: raw + [seconds])
        async let cleaned: LyricsResponse = cleanTitle == title && lead == artist ? .empty : requestLyrics(path: "get", items: clean + [seconds])
        async let search: LyricsResponse = requestLyrics(path: "search", items: clean)
        // Free-text search finds songs a catalogue files under a slightly different credit.
        async let free: LyricsResponse = requestLyrics(path: "search", items: [.init(name: "q", value: cleanTitle + " " + lead)])
        let (exactAnswer, looseAnswer, cleanedAnswer, searchAnswer, freeAnswer) = await (exact, loose, cleaned, search, free)

        var sawUnavailable = false
        for answer in [exactAnswer, looseAnswer, cleanedAnswer] {
            switch answer {
            case .single(let result) where LyricsMatching.matches(result.candidate, title: title, artist: artist, duration: duration):
                return .found(result)
            case .unavailable: sawUnavailable = true
            default: break
            }
        }
        var definiteNo = true
        for answer in [searchAnswer, freeAnswer] {
            switch answer {
            case .list(let results):
                if let best = LyricsMatching.best(results.map(\.candidate), title: title, artist: artist, duration: duration),
                   let result = results.first(where: { $0.candidate == best }) { return .found(result) }
            case .unavailable: sawUnavailable = true; definiteNo = false
            default: break
            }
        }
        _ = definiteNo
        return sawUnavailable ? .unavailable : .notFound
    }

    // MARK: Memory of recent songs

    @MainActor private static var lyricCache: [String: LyricsLookup] = [:]
    @MainActor private static var lyricCacheOrder: [String] = []

    @MainActor private static func remember(_ lookup: LyricsLookup, for key: String) {
        if lyricCache[key] == nil { lyricCacheOrder.append(key) }
        lyricCache[key] = lookup
        while lyricCacheOrder.count > 30 { lyricCache[lyricCacheOrder.removeFirst()] = nil }
    }

    private enum LyricsResponse { case single(LyricsLookup), list([LyricsLookup]), empty, unavailable }

    /// LRCLIB answers 503 for a share of requests; a quick second or third try usually succeeds.
    private static func requestLyrics(path: String, items: [URLQueryItem]) async -> LyricsResponse {
        var result = await requestLyricsOnce(path: path, items: items)
        for _ in 0..<2 {
            guard case .unavailable = result else { break }
            try? await Task.sleep(for: .milliseconds(600))
            if Task.isCancelled { return .empty }
            result = await requestLyricsOnce(path: path, items: items)
        }
        return result
    }

    private static func requestLyricsOnce(path: String, items: [URLQueryItem]) async -> LyricsResponse {
        var components = URLComponents(string: "https://lrclib.net/api/\(path)")!
        components.queryItems = items
        guard let url = components.url else { return .empty }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 6)
        request.setValue("DynaMac/1.0 (https://dynamac.app)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await lyricsSession.data(for: request)
            guard let http = response as? HTTPURLResponse else { return .unavailable }
            if http.statusCode == 404 { return .empty }
            guard http.statusCode == 200 else { return http.statusCode == 429 || (500...599).contains(http.statusCode) ? .unavailable : .empty }
            guard data.count < 1_000_000 else { return .empty }
            if path == "search" {
                // One malformed entry must not discard the rest.
                let entries = (try? JSONSerialization.jsonObject(with: data) as? [Any]) ?? []
                return .list(entries.compactMap { try? JSONSerialization.data(withJSONObject: $0) }
                    .compactMap { try? JSONDecoder().decode(LyricsLookup.self, from: $0) })
            }
            return (try? JSONDecoder().decode(LyricsLookup.self, from: data)).map { .single($0) } ?? .empty
        } catch is CancellationError {
            return .empty
        } catch {
            NSLog("Dynamac lyrics request failed: \(error.localizedDescription)")
            return .unavailable
        }
    }

    // Ephemeral requests avoid persisting listening metadata or lyric responses.
    private static let lyricsSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 6
        configuration.timeoutIntervalForResource = 10
        return URLSession(configuration: configuration)
    }()

    private struct LyricsLookup: Decodable {
        let trackName: String
        let artistName: String
        let albumName: String?
        let duration: Double
        let plainLyrics: String?
        let syncedLyrics: String?

        var candidate: LyricsMatching.Candidate {
            .init(title: trackName, artist: artistName, duration: duration, hasLyrics: !(plainLyrics ?? syncedLyrics ?? "").isEmpty)
        }
    }

    /// Lines are shown a quarter of a second early: a line that appears as it is sung already feels late.
    static let lyricsLead = 0.25

    /// Lyrics are on and the lookup is over with nothing to show. Retrying and loading do not count.
    var lyricsMissing: Bool {
        Defaults[.enableLyrics] && !isFetchingLyrics && syncedLyrics.isEmpty && currentLyrics.isEmpty
            && (lyricsStatus == .notFound || lyricsStatus == .failed)
    }

    func lyricLine(at elapsed: Double) -> String {
        LyricsTimeline.line(at: elapsed + lyricsOffset + Self.lyricsLead, in: syncedLyrics)
    }
}
