//
//  AgentTranscriptActivity.swift
//  Whether an agent is mid-turn, read from the session file the agent itself writes.
//
//  Window text is a weak signal (several windows hide it, Accessibility may be off). Claude Code, Codex and
//  Cursor each append to a local session file as they work, so the end of that file says whether a turn is
//  running. Only the last lines are read, only their type and stop markers are looked at, and nothing is
//  stored or sent. The project folder name is taken from the file's own working-directory field.
//

import Foundation

enum AgentTranscriptActivity {
    enum Kind: String, CaseIterable, Sendable { case claude, codex, cursor }

    struct Reading: Equatable, Sendable {
        var isLive: Bool
        var project: String?
        var updatedAt: Date
        /// The session file's own name without its extension. Claude Code names it after the session id and Codex
        /// ends it with the thread id, so a report can be matched to exactly this session.
        var sessionID: String = ""
    }

    /// Several sessions can run at once, so each file gets its own reading. Most recent first, capped.
    static let maxSessions = 12

    /// A mid-turn file that has gone quiet this long is treated as abandoned.
    static let claudeWindow: TimeInterval = 180
    static let codexWindow: TimeInterval = 120
    static let cursorWindow: TimeInterval = 20
    /// Only files touched this recently are even opened.
    static let candidateWindow: TimeInterval = 190
    static let tailBytes = 65_536

    // MARK: Classification (pure)

    /// `lines` are the last complete lines of the file, oldest first.
    static func isLive(kind: Kind, lines: [String], modified: Date, now: Date) -> Bool {
        let age = now.timeIntervalSince(modified)
        guard age >= 0 || age > -5 else { return false }
        switch kind {
        case .cursor:
            return age < cursorWindow
        case .claude:
            guard age < claudeWindow else { return false }
            for line in lines.reversed() {
                if line.contains("Request interrupted by user") { return false }
                guard let object = json(line), let type = object["type"] as? String else { continue }
                switch type {
                case "assistant":
                    let reason = (object["message"] as? [String: Any])?["stop_reason"] as? String
                    return !(reason == "end_turn" || reason == "stop_sequence" || reason == "max_tokens")
                case "user": return true
                case "system": return false
                default: continue
                }
            }
            return age < 30
        case .codex:
            guard age < codexWindow else { return false }
            for line in lines.reversed() {
                guard let object = json(line) else { continue }
                if object["type"] as? String == "event_msg",
                   let kind = (object["payload"] as? [String: Any])?["type"] as? String {
                    if kind == "token_count" { continue }
                    return !(kind == "task_complete" || kind == "turn_aborted")
                }
                if object["type"] as? String == "session_meta" { return false }
                return true
            }
            return age < 30
        }
    }

    static func project(kind: Kind, lines: [String]) -> String? {
        guard kind == .claude else { return nil }
        for line in lines.reversed() {
            if let cwd = json(line)?["cwd"] as? String, !cwd.isEmpty {
                return URL(fileURLWithPath: cwd).lastPathComponent
            }
        }
        return nil
    }

    private static func json(_ line: String) -> [String: Any]? {
        guard line.first == "{", let data = line.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    // MARK: Reading files

    /// Every recently touched session file for a tool, newest first.
    static func scanRecent(kind: Kind, home: URL = FileManager.default.homeDirectoryForCurrentUser, now: Date = Date()) -> [Reading] {
        recentFiles(kind: kind, home: home, now: now).prefix(maxSessions).map { url, modified in
            let lines = tailLines(of: url)
            return Reading(isLive: isLive(kind: kind, lines: lines, modified: modified, now: now),
                           project: project(kind: kind, lines: lines), updatedAt: modified,
                           sessionID: url.deletingPathExtension().lastPathComponent)
        }
    }

    private static func roots(kind: Kind, home: URL, now: Date) -> [URL] {
        let fm = FileManager.default
        switch kind {
        case .claude:
            let base = home.appendingPathComponent(".claude/projects")
            return ((try? fm.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)) ?? [])
        case .codex:
            let calendar = Calendar(identifier: .gregorian)
            return [now, now.addingTimeInterval(-86_400)].map { day in
                let c = calendar.dateComponents([.year, .month, .day], from: day)
                return home.appendingPathComponent(String(format: ".codex/sessions/%04d/%02d/%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0))
            }
        case .cursor:
            let base = home.appendingPathComponent(".cursor/projects")
            return ((try? fm.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)) ?? [])
                .map { $0.appendingPathComponent("agent-transcripts") }
                .flatMap { (try? fm.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? [] }
        }
    }

    private static func recentFiles(kind: Kind, home: URL, now: Date) -> [(URL, Date)] {
        let fm = FileManager.default
        var found: [(URL, Date)] = []
        for root in roots(kind: kind, home: home, now: now) {
            let files = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            for file in files where file.pathExtension == "jsonl" {
                guard let date = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                      now.timeIntervalSince(date) < candidateWindow else { continue }
                found.append((file, date))
            }
        }
        return found.sorted { $0.1 > $1.1 }
    }

    /// The last complete lines of a file, reading no more than `tailBytes` from the end.
    static func tailLines(of url: URL) -> [String] {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return [] }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return [] }
        let start = size > UInt64(tailBytes) ? size - UInt64(tailBytes) : 0
        try? handle.seek(toOffset: start)
        guard let data = try? handle.readToEnd(), let text = String(data: data, encoding: .utf8) else { return [] }
        var lines = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        if start > 0, !lines.isEmpty { lines.removeFirst() }
        return lines
    }

    // MARK: Crossing the helper boundary

    /// The sandboxed app cannot see these folders; its unsandboxed helper scans and sends this JSON back.
    static func scanAll(kinds: [Kind]) -> [Kind: [Reading]] {
        var found: [Kind: [Reading]] = [:]
        for kind in kinds {
            let readings = scanRecent(kind: kind)
            if !readings.isEmpty { found[kind] = readings }
        }
        return found
    }

    static func encode(_ readings: [Kind: [Reading]]) -> String {
        var object: [String: [[String: Any]]] = [:]
        for (kind, list) in readings {
            object[kind.rawValue] = list.map { reading in
                var row: [String: Any] = ["live": reading.isLive, "at": reading.updatedAt.timeIntervalSince1970, "id": reading.sessionID]
                if let project = reading.project { row["project"] = project }
                return row
            }
        }
        guard let data = try? JSONSerialization.data(withJSONObject: object), let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    static func decode(_ json: String) -> [Kind: [Reading]] {
        guard let data = json.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: [[String: Any]]] else { return [:] }
        var out: [Kind: [Reading]] = [:]
        for (name, rows) in object {
            guard let kind = Kind(rawValue: name) else { continue }
            out[kind] = rows.compactMap { row in
                guard let live = row["live"] as? Bool, let at = row["at"] as? Double else { return nil }
                return Reading(isLive: live, project: row["project"] as? String, updatedAt: Date(timeIntervalSince1970: at),
                               sessionID: row["id"] as? String ?? "")
            }
        }
        return out
    }
}
