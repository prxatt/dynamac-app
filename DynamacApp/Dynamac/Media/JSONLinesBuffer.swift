import Foundation

/// Collects bytes from a pipe and hands back complete newline-terminated lines.
/// Chunks may end anywhere, even inside a multi-byte character.
struct JSONLinesBuffer {
    private var pending = Data()

    /// Appends a chunk and returns every line it completed, without the newline. Blank lines are dropped.
    mutating func append(_ chunk: Data) -> [Data] {
        pending.append(chunk)
        var lines: [Data] = []
        while let newline = pending.firstIndex(of: 0x0A) {
            let line = pending[pending.startIndex..<newline]
            if !line.isEmpty { lines.append(Data(line)) }
            pending = Data(pending[pending.index(after: newline)...])
        }
        return lines
    }

    /// Decodes completed lines, skipping any that are not valid updates.
    mutating func decodeUpdates(_ chunk: Data) -> [NowPlayingUpdate] {
        let decoder = JSONDecoder()
        return append(chunk).compactMap { try? decoder.decode(NowPlayingUpdate.self, from: $0) }
    }
}
