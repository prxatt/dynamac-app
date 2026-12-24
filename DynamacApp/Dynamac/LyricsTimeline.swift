import Foundation

/// LRC timing only. This parser conveys no rights to the underlying lyrics.
enum LyricsTimeline {
    private static let timestamp = try! NSRegularExpression(pattern: #"\[(\d+):(\d{2})(?:\.(\d{1,3}))?\]"#)
    private static let offsetTag = try! NSRegularExpression(pattern: #"(?i)\[offset:([+-]?\d+)\]"#)

    static func parse(_ source: String) -> [(time: Double, text: String)] {
        let source = String(source.prefix(200_000))
        let nsSource = source as NSString
        let offsetMatch = offsetTag.firstMatch(in: source, range: NSRange(location: 0, length: nsSource.length))
        let offset = offsetMatch.flatMap { Double(nsSource.substring(with: $0.range(at: 1))) }.map { $0 / 1000 } ?? 0
        var lines: [(time: Double, text: String)] = []
        for line in source.components(separatedBy: .newlines) {
            let ns = line as NSString
            let matches = timestamp.matches(in: line, range: NSRange(location: 0, length: ns.length))
            guard let last = matches.last else { continue }
            let text = ns.substring(from: NSMaxRange(last.range)).trimmingCharacters(in: .whitespaces)
            for match in matches {
                guard let minutes = Double(ns.substring(with: match.range(at: 1))),
                      let seconds = Double(ns.substring(with: match.range(at: 2))), seconds < 60 else { continue }
                let fractionRange = match.range(at: 3)
                let fraction = fractionRange.location == NSNotFound ? 0 : (Double("0." + ns.substring(with: fractionRange)) ?? 0)
                // Positive LRC offset advances the lyric against the playback clock.
                lines.append((max(0, minutes * 60 + seconds + fraction - offset), text))
            }
        }
        return lines.enumerated().sorted { $0.element.time == $1.element.time ? $0.offset < $1.offset : $0.element.time < $1.element.time }.map(\.element)
    }

    static func line(at elapsed: Double, in lines: [(time: Double, text: String)]) -> String {
        guard elapsed.isFinite else { return "" }
        var lower = 0
        var upper = lines.count
        while lower < upper {
            let middle = (lower + upper) / 2
            if lines[middle].time <= elapsed { lower = middle + 1 } else { upper = middle }
        }
        return lower == 0 ? "" : lines[lower - 1].text
    }
}
