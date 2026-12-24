import Foundation

/// Small wire format shared by the app, helper and regression harness. No AX trees cross XPC.
struct AgentWindowBridgePayload: Codable, Equatable, Sendable {
    enum Status: String, Codable, Sendable {
        case ready, permissionRequired, busy, timedOut, unavailable

        /// A failed read is not evidence that macOS revoked a previously confirmed grant.
        func accessibilityTrust(previous: Bool) -> Bool {
            switch self {
            case .ready: return true
            case .permissionRequired: return false
            case .busy, .timedOut, .unavailable: return previous
            }
        }
    }
    struct Window: Codable, Equatable, Sendable {
        var title: String
        var isGenerating: Bool
        /// The original explicit context label, never a quota or inferred token count.
        var contextLabel: String?
    }
    struct Host: Codable, Equatable, Sendable {
        var tool: String
        var bundleIdentifier: String
        var pid: Int32
        var windows: [Window]
    }
    var version = 1
    var status: Status
    var observedAt: Date = Date()
    var hosts: [Host] = []

    static let bundleIDs: [String: Set<String>] = [
        "Cursor": ["com.todesktop.230313mzl4w4u92", "com.cursor.Cursor", "com.cursor.cursor", "com.cursor.ide"],
        "Claude": ["com.anthropic.claudefordesktop", "com.anthropic.claude", "com.anthropic.Claude", "com.anthropic.claude-code", "com.anthropic.claudecode"],
        "Codex": ["com.openai.codex", "com.openai.Codex", "com.openai.chatgpt.codex", "com.openai.chat", "com.openai.ChatGPT"],
    ]

    static func decode(_ json: String, now: Date = Date()) -> Self? {
        guard json.utf8.count <= 32_768, let data = json.data(using: .utf8),
              let value = try? JSONDecoder().decode(Self.self, from: data), value.version == 1,
              (-2...10).contains(now.timeIntervalSince(value.observedAt)), value.hosts.count <= 6 else { return nil }
        guard value.status == .ready || value.hosts.isEmpty else { return nil }
        var pids = Set<Int32>()
        for host in value.hosts {
            guard host.pid > 0, pids.insert(host.pid).inserted,
                  bundleIDs[host.tool]?.contains(host.bundleIdentifier) == true, host.windows.count <= 4 else { return nil }
            for window in host.windows {
                guard window.title.count <= 240 else { return nil }
                if let label = window.contextLabel, AgentContextReading.parse(label) == nil { return nil }
            }
        }
        return value
    }

    static func contextLabel(from labels: [String], complete: Bool) -> String? {
        guard complete else { return nil }
        let readings = labels.compactMap { label -> (String, AgentContextReading)? in
            AgentContextReading.parse(label).map { (label, $0) }
        }
        let unique = Set(readings.map { "\($0.1.headline)|\($0.1.percentUsed ?? -1)" })
        return unique.count == 1 ? readings.first?.0 : nil
    }

    /// Tool-wide fallback is valid only for one host and exactly one window.
    /// Session-specific rows always use their own MCP report instead.
    func unambiguousContext(for tool: String, now: Date = Date()) -> AgentContextReading? {
        guard status == .ready, (-2...10).contains(now.timeIntervalSince(observedAt)) else { return nil }
        let matches = hosts.filter { $0.tool == tool }
        guard matches.count == 1, matches[0].windows.count == 1,
              let label = matches[0].windows[0].contextLabel else { return nil }
        return AgentContextReading.parse(label)
    }
}

/// Read only agent chrome. A Claude browser preview and conversation body are
/// separate surfaces, even when Electron exposes them in the same AX window.
enum AgentWindowScanPolicy {
    static func skipsClaudeSubtree(role: String, label: String, url: String?) -> Bool {
        if ["Sidebar", "Chat messages", "Browser", "Browser tabs", "Notifications"].contains(label) { return true }
        guard role == "AXWebArea", let url, let parsed = URL(string: url) else { return false }
        return parsed.scheme != "file" && parsed.host != "claude.ai"
    }

    static func isComposerInput(role: String, description: String) -> Bool {
        ["AXTextArea", "AXTextField"].contains(role) && description.lowercased().contains("prompt")
    }

    static func generationControl(_ label: String, besideComposer: Bool = false) -> Bool {
        let text = label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if besideComposer && text == "stop" { return true }
        return ["stop generating", "stop response", "cancel generation", "generating response",
                "generating…", "generating...", "is generating", "is thinking",
                "working on your request", "applying changes"].contains(where: text.contains)
    }

    static func contextControl(_ label: String) -> String {
        // Claude's single Usage control combines context and account allowance.
        // Isolate only its explicitly named context portion, never the quota.
        guard label.lowercased().hasPrefix("usage: context "),
              let end = label.range(of: ", Weekly", options: .caseInsensitive) else { return label }
        return String(label[..<end.lowerBound]).replacingOccurrences(of: "Usage: ", with: "")
    }
}
