//
//  AgentStatusBridge.swift
//  Reads agent-reported status from ~/.dynamac/agent-status.json (MCP / CLI bridge).
//

import Foundation

struct AgentReportedStatus: Equatable, Sendable {
    var storageKey: String
    var tool: AgentTool
    var task: String
    var file: String?
    var workspace: String?
    var isLive: Bool
    var reportedState: AgentReportedState? = nil
    var updatedAt: Date
    /// Optional context usage 0…100 from the agent via LIVE MCP.
    var usagePercent: Int?
    var usageLabel: String?
    var usageSource: String? = nil
    var usageObservedAt: Date? = nil
    /// Measured size of the last request, for sources that cannot name the window.
    var contextTokens: Int? = nil

    var sessionLabel: String? {
        if let workspace, !workspace.isEmpty {
            return (workspace as NSString).lastPathComponent
        }
        if storageKey.contains("::") {
            let suffix = storageKey.split(separator: "::", maxSplits: 1).last.map(String.init) ?? ""
            if !suffix.isEmpty { return (suffix as NSString).lastPathComponent }
        }
        return nil
    }

    /// Primary HUD line — agent task / chat summary only.
    var taskLine: String {
        task.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var displayLine: String { taskLine }
}

@MainActor
enum AgentStatusBridge {
    private static let displayMaxAge: TimeInterval = AgentStatusFreshness.displayMaxAge
    private static var cache = AgentStatusCache<AgentReportedStatus>()
    private(set) static var completionEvents: [String: Date] = [:]
    private(set) static var sessionUpdates: [String: Date] = [:]
    /// Plan limits from Claude Code's status line (terminal sessions); nil when never reported.
    private(set) static var claudeAccountUsage: ClaudeAccountUsage?
    /// This Mac's own Claude Code use for the current 5-hour block, from local files.
    private(set) static var claudeLocalUsage: ClaudeLocalUsage?

    nonisolated static var statusFileURL: URL {
        DynamacStorage.realUserHomeURL
            .appendingPathComponent(".dynamac", isDirectory: true)
            .appendingPathComponent("agent-status.json")
    }

    /// Recent work label — survives brief MCP gaps (up to displayMaxAge).
    static func latest(for tool: AgentTool) -> AgentReportedStatus? {
        recentSessions(for: tool).first
    }

    static func session(forStorageKey key: String) -> AgentReportedStatus? {
        guard let entry = cache.entries[key] else { return nil }
        guard (-5...displayMaxAge).contains(Date().timeIntervalSince(entry.updatedAt)) else { return nil }
        return entry
    }

    static func recentSessions(for tool: AgentTool? = nil) -> [AgentReportedStatus] {
        return cache.entries.values
            .filter { entry in
                guard tool == nil || entry.tool == tool else { return false }
                return (-5...displayMaxAge).contains(Date().timeIntervalSince(entry.updatedAt))
            }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    /// Active only while a recent report explicitly says working.
    static func isSessionLive(_ entry: AgentReportedStatus) -> Bool {
        AgentLifecyclePolicy.resolve(reportedLive: entry.isLive, reportedState: entry.reportedState, updatedAt: entry.updatedAt, activityHint: false) == .thinking
    }

    /// Short pulse window for orb / generating animation only.
    static func isSessionPulsing(_ entry: AgentReportedStatus) -> Bool {
        isSessionLive(entry)
    }

    static func latestLive(for tool: AgentTool) -> AgentReportedStatus? {
        recentSessions(for: tool).first { isSessionLive($0) }
    }

    static func refreshCache() async {
        guard let root = await loadAll() else { return }
        cache.replace(ifLoaded: parsePayload(root))
        claudeAccountUsage = root.claudeAccountUsage
        claudeLocalUsage = root.claudeLocalUsage
        sessionUpdates = root.agents.reduce(into: [:]) { result, row in
            guard parseTool(fromStorageKey: row.key) != nil else { return }
            result[normalizeStorageKey(row.key, workspace: row.value.workspace)] = row.value.date
        }
        completionEvents = (root.completions ?? [:]).reduce(into: [:]) { result, row in
            guard parseTool(fromStorageKey: row.key) != nil, row.value.reportedState == .completed else { return }
            result[normalizeStorageKey(row.key, workspace: row.value.workspace)] = row.value.date
        }
    }

    nonisolated private static func loadAll() async -> AgentStatusPayload? {
        if let json = await XPCHelperClient.shared.readAgentStatusJSON(),
           let parsed = AgentStatusPayload.decode(json) {
            return parsed
        }
        if let data = BoundedRead.data(at: statusFileURL, maxBytes: 4_000_000),
           let json = String(data: data, encoding: .utf8),
           let parsed = AgentStatusPayload.decode(json) {
            return parsed
        }
        return nil
    }

    nonisolated private static func parsePayload(_ root: AgentStatusPayload) -> [String: AgentReportedStatus] {
        var entries = root.agents
        for (key, entry) in root.completions ?? [:] where entries[key] == nil && entry.reportedState == .completed {
            entries[key] = entry
        }
        var out: [String: AgentReportedStatus] = [:]
        for (key, value) in entries {
            guard let tool = parseTool(fromStorageKey: key) else { continue }
            let updated = value.date
            let normalizedKey = normalizeStorageKey(key, workspace: value.workspace)
            out[normalizedKey] = AgentReportedStatus(
                storageKey: normalizedKey,
                tool: tool,
                task: value.task ?? "",
                file: value.file,
                workspace: value.workspace,
                isLive: value.live ?? false,
                reportedState: value.reportedState,
                updatedAt: updated,
                usagePercent: value.resolvedPercent,
                usageLabel: value.resolvedLabel,
                usageSource: value.usageSource,
                usageObservedAt: value.usageDate,
                contextTokens: value.contextTokens.flatMap { $0 > 0 && $0 < 100_000_000 ? $0 : nil }
            )
        }
        // Valid empty data is a clear, not a read failure.
        return out
    }

    nonisolated private static func parseTool(fromStorageKey key: String) -> AgentTool? {
        let head: String
        if let separator = key.range(of: "::") {
            head = String(key[..<separator.lowerBound])
        } else {
            head = key
        }
        return resolveToolName(head)
    }

    /// Accept Composer / Auto / ChatGPT labels written by agents.
    nonisolated private static func resolveToolName(_ raw: String) -> AgentTool? {
        if let tool = AgentTool(rawValue: raw) { return tool }
        switch raw.lowercased() {
        case "composer", "auto":
            return .cursor
        case "chatgpt", "openai", "openai codex":
            return .codex
        default:
            return nil
        }
    }

    /// Legacy MCP wrote `Cursor` even when workspace was set — normalize to per-session keys.
    nonisolated private static func normalizeStorageKey(_ key: String, workspace: String?) -> String {
        guard !key.contains("::"), let workspace, !workspace.isEmpty else { return key }
        guard let tool = resolveToolName(key) else { return key }
        return "\(tool.rawValue)::\(workspace)"
    }

}
