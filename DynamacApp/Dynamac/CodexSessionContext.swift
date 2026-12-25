import Foundation
import CoreFoundation

/// Read-only, exact-thread Codex telemetry. No conversation content leaves this reader.
enum CodexSessionContext {
    struct Reading: Equatable {
        let used: Int
        let capacity: Int
        let observedAt: Date

        var percentUsed: Int { Int((Double(used) / Double(capacity) * 100).rounded()) }
        var label: String { "\(capacity - used) tokens left" }
    }

    // The status file is read every couple of seconds. Finding a chat's file means walking the sessions tree and
    // reading it means parsing up to a megabyte, so both are remembered until the file actually changes.
    private static let lock = NSLock()
    private nonisolated(unsafe) static var located: [String: (url: URL, at: Date)] = [:]
    private nonisolated(unsafe) static var readings: [String: (stamp: String, reading: Reading?)] = [:]

    /// `locationTTL` is how long a found file is trusted before the tree is walked again. A resumed chat starts a new
    /// file, so it cannot be forever.
    static func enrich(_ json: String, sessionsRoot: URL, now: Date = Date(), locationTTL: TimeInterval = 15) -> String {
        guard json.utf8.count <= 262_144,
              let data = json.data(using: .utf8),
              var root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              var agents = root["agents"] as? [String: Any], agents.count <= 64 else { return json }
        var requests: [(String, String, String)] = []
        for (key, raw) in agents {
            let parts = key.components(separatedBy: "::")
            guard parts.count == 2, ["codex", "chatgpt", "openai codex"].contains(parts[0].lowercased()),
                  UUID(uuidString: parts[1]) != nil,
                  let entry = raw as? [String: Any], let workspace = entry["workspace"] as? String,
                  workspace.hasPrefix("/"), let stamp = entry["updatedAt"] as? String,
                  let updated = date(stamp), AgentStatusFreshness.isFresh(updated, now: now),
                  // Any explicit measurement, even invalid, owns its report. Never override it.
                  entry["usagePercent"] == nil, entry["usageLabel"] == nil,
                  entry["usage_percent"] == nil, entry["usage_label"] == nil else { continue }
            requests.append((key, parts[1].lowercased(), workspace))
        }
        guard !requests.isEmpty, requests.count <= 4 else { return json }
        let ids = Set(requests.map { $0.1 })
        lock.lock()
        var files: [String: URL] = [:]
        for id in ids {
            if let hit = located[sessionsRoot.path + "|" + id], Date().timeIntervalSince(hit.at) < locationTTL,
               FileManager.default.fileExists(atPath: hit.url.path) { files[id] = hit.url }
        }
        lock.unlock()
        let missing = ids.subtracting(files.keys)
        if !missing.isEmpty, let found = locate(missing, root: sessionsRoot) {
            files.merge(found) { _, new in new }
            lock.lock()
            for (id, url) in found { located[sessionsRoot.path + "|" + id] = (url, Date()) }
            lock.unlock()
        }
        for (key, id, workspace) in requests {
            guard let file = files[id], let reading = cachedReading(file, id: id, workspace: workspace, now: now),
                  var entry = agents[key] as? [String: Any] else { continue }
            entry["usagePercent"] = reading.percentUsed
            entry["usageLabel"] = reading.label
            entry["usageSource"] = "codexSession"
            entry["usageObservedAt"] = ISO8601DateFormatter().string(from: reading.observedAt)
            agents[key] = entry
        }
        root["agents"] = agents
        guard let encoded = try? JSONSerialization.data(withJSONObject: root),
              let result = String(data: encoded, encoding: .utf8) else { return json }
        return result
    }

    /// Bounded path inventory; never choose a chat solely by its workspace or file contents.
    private static func locate(_ ids: Set<String>, root: URL) -> [String: URL]? {
        let keys: [URLResourceKey] = [.isSymbolicLinkKey, .isRegularFileKey, .contentModificationDateKey]
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return nil }
        let deadline = Date().addingTimeInterval(0.4)
        var latest: [String: (URL, Date)] = [:]
        var ambiguous = Set<String>()
        var count = 0
        for case let url as URL in enumerator {
            count += 1
            guard count <= 10_000, Date() < deadline else { return nil }
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            if values.isSymbolicLink == true { enumerator.skipDescendants(); continue }
            guard values.isRegularFile == true, url.pathExtension == "jsonl",
                  let modified = values.contentModificationDate else { continue }
            let name = url.lastPathComponent.lowercased()
            for id in ids where name.hasPrefix("rollout-") && name.contains(id) {
                if let old = latest[id] {
                    if modified > old.1 { latest[id] = (url, modified); ambiguous.remove(id) }
                    else if modified == old.1 { ambiguous.insert(id) }
                } else { latest[id] = (url, modified) }
            }
        }
        return latest.filter { !ambiguous.contains($0.key) }.mapValues { $0.0 }
    }

    /// Same file, same size and modification time: nothing new was written, so the last answer still stands.
    private static func cachedReading(_ url: URL, id: String, workspace: String, now: Date) -> Reading? {
        let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        let stamp = "\(url.path):\(values?.contentModificationDate?.timeIntervalSince1970 ?? 0):\(values?.fileSize ?? 0)"
        lock.lock()
        if let hit = readings[id], hit.stamp == stamp { lock.unlock(); return hit.reading }
        lock.unlock()
        let fresh = read(url, id: id, workspace: workspace, now: now)
        lock.lock(); readings[id] = (stamp, fresh); lock.unlock()
        return fresh
    }

    private static func read(_ url: URL, id: String, workspace: String, now: Date) -> Reading? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let header = try? handle.read(upToCount: 65_536),
              let firstEnd = header.firstIndex(of: 10),
              let meta = (try? JSONSerialization.jsonObject(with: header.prefix(upTo: firstEnd))) as? [String: Any],
              meta["type"] as? String == "session_meta", let payload = meta["payload"] as? [String: Any],
              (payload["id"] as? String)?.lowercased() == id,
              let cwd = payload["cwd"] as? String,
              URL(fileURLWithPath: cwd).standardizedFileURL.path == URL(fileURLWithPath: workspace).standardizedFileURL.path,
              let end = try? handle.seekToEnd() else { return nil }
        let start = end > 1_048_576 ? end - 1_048_576 : 0
        guard (try? handle.seek(toOffset: start)) != nil, let tail = try? handle.read(upToCount: 1_048_576) else { return nil }
        var lines = tail.split(separator: 10, omittingEmptySubsequences: false)
        if start > 0, !lines.isEmpty { lines.removeFirst() } // discard partial first record
        // Ignore unfinished records while Codex is appending to the log.
        if tail.last != 10, !lines.isEmpty { lines.removeLast() }
        return parse(lines, now: now)
    }

    static func parse(_ lines: [Data], now: Date) -> Reading? {
        var latest: Reading?
        for line in lines {
            guard line.count <= 65_536, let text = String(data: line, encoding: .utf8),
                  text.contains("\"token_count\"") || text.contains("\"compacted\"") || text.contains("\"context_compacted\""),
                  let row = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else { continue }
            let kind = row["type"] as? String
            let payload = row["payload"] as? [String: Any]
            if kind == "compacted" || (kind == "event_msg" && payload?["type"] as? String == "context_compacted") {
                latest = nil
                continue
            }
            guard kind == "event_msg", payload?["type"] as? String == "token_count" else { continue }
            // A null info event only updates rate limits; it supplies no replacement context.
            guard let info = payload?["info"] as? [String: Any] else { continue }
            latest = nil
            guard let last = info["last_token_usage"] as? [String: Any],
                  let used = integer(last["total_tokens"]), let capacity = integer(info["model_context_window"]),
                  used >= 0, capacity > 0, used <= capacity,
                  let stamp = row["timestamp"] as? String, let observed = date(stamp),
                  AgentStatusFreshness.isFresh(observed, now: now) else { continue }
            latest = Reading(used: used, capacity: capacity, observedAt: observed)
        }
        return latest
    }

    private static func integer(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let n = number.doubleValue
        guard n.isFinite, n.rounded() == n, n >= 0, n <= Double(Int32.max) else { return nil }
        return Int(n)
    }

    private static func date(_ text: String) -> Date? {
        AgentStatusTimestamp.parse(text)
    }
}
