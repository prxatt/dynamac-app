import Foundation

/// Decides whether a lyric-provider result is the track that is playing. Strict enough never to show another
/// song's words, tolerant of the ways catalogues spell the same song differently.
enum LyricsMatching {
    struct Candidate: Equatable {
        var title: String
        var artist: String
        var duration: Double
        var hasLyrics: Bool
    }

    private static let versionWords = ["remaster", "remastered", "version", "live", "mono", "stereo", "edit", "single", "deluxe", "radio", "mix", "explicit", "clean"]

    static func canonical(_ value: String) -> String {
        var text = value.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        // Drop (…) and […] asides such as "(feat. X)" or "(Remastered 2011)".
        text = text.replacingOccurrences(of: #"[\(\[][^\)\]]*[\)\]]"#, with: " ", options: .regularExpression)
        // Drop a trailing " - Remastered 2011" style suffix, but keep real subtitles.
        if let dash = text.range(of: " - ") {
            let tail = text[dash.upperBound...]
            if versionWords.contains(where: { tail.contains($0) }) { text = String(text[..<dash.lowerBound]) }
        }
        let allowed = CharacterSet.alphanumerics.union(.whitespaces)
        text = String(text.unicodeScalars.map { allowed.contains($0) ? Character($0) : " " })
        return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The title as a person would type it into a search box: no "(feat. X)" asides, no "- 2023 Remaster" tails.
    static func searchTitle(_ value: String) -> String {
        var text = value.replacingOccurrences(of: #"[\(\[][^\)\]]*[\)\]]"#, with: " ", options: .regularExpression)
        let lowered = text.lowercased()
        if let dash = lowered.range(of: " - "), versionWords.contains(where: { lowered[dash.upperBound...].contains($0) }) {
            text = String(text[..<text.index(text.startIndex, offsetBy: lowered.distance(from: lowered.startIndex, to: dash.lowerBound))])
        }
        return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The first named artist, for a search that should not be thrown off by "A & B" or "A, feat. B".
    static func leadArtist(_ value: String) -> String {
        let spaced = value.replacingOccurrences(of: #"(?i)\b(feat\.?|ft\.?|featuring|with)\b|[,&/;]|\s[x×]\s"#, with: ",", options: .regularExpression)
        return spaced.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? value
    }

    /// Two credits are the same act when they share a name, or when one name is the other with a word dropped
    /// ("Magic Hippies" and "Magic City Hippies"). A single shared word never counts.
    static func artistsAgree(_ left: String, _ right: String) -> Bool {
        let a = artistTokens(left), b = artistTokens(right)
        if !a.isDisjoint(with: b) { return true }
        for x in a {
            for y in b {
                let wx = Set(x.split(separator: " ")), wy = Set(y.split(separator: " "))
                let (small, large) = wx.count <= wy.count ? (wx, wy) : (wy, wx)
                if small.count >= 2 && small.isSubset(of: large) { return true }
            }
        }
        return false
    }

    static func artistTokens(_ value: String) -> Set<String> {
        let spaced = value.replacingOccurrences(of: #"(?i)\b(feat\.?|ft\.?|featuring|with|and)\b|[,&/;]|\s[x×]\s"#, with: ",", options: .regularExpression)
        return Set(spaced.split(separator: ",").map { canonical(String($0)) }.filter { !$0.isEmpty })
    }

    /// Catalogues time the same recording a few seconds apart (a 3:29 stream can be 3:33 elsewhere), so the
    /// length only has to be close; title and artist must still agree.
    static func matches(_ candidate: Candidate, title: String, artist: String, duration: Double, tolerance: Double = 4) -> Bool {
        guard candidate.duration.isFinite, duration.isFinite, abs(candidate.duration - duration) <= tolerance else { return false }
        guard canonical(candidate.title) == canonical(title), !canonical(title).isEmpty else { return false }
        return artistsAgree(candidate.artist, artist)
    }

    /// The closest-length match that actually has lyrics.
    static func best(_ candidates: [Candidate], title: String, artist: String, duration: Double, tolerance: Double = 4) -> Candidate? {
        candidates.filter { $0.hasLyrics && matches($0, title: title, artist: artist, duration: duration, tolerance: tolerance) }
            .min { abs($0.duration - duration) < abs($1.duration - duration) }
    }
}
