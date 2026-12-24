//
//  AgentTokenUsageReader.swift
//  Usage / context readout — Claude & Codex first (AX + MCP), Cursor best-effort.
//

import AppKit
import Defaults
import Foundation

struct AgentTokenUsage: Equatable, Sendable {
    /// Primary line — e.g. "62% context" or "128k tokens left".
    var headline: String
    var percentUsed: Int?
    var detail: String?
    /// Where the number came from.
    var source: Source = .accessibility
    var observedAt: Date = Date()

    enum Source: String, Equatable, Sendable {
        case mcp
        case accessibility
        case codexSession
        case unavailable
    }

    var isUsable: Bool {
        guard source != .unavailable, (-5...120).contains(Date().timeIntervalSince(observedAt)) else { return false }
        if percentUsed != nil { return true }
        let h = headline.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !h.isEmpty else { return false }
        let lower = h.lowercased()
        if lower.contains("not visible") || lower.contains("limited") || lower.contains("enable accessibility") {
            return false
        }
        return true
    }
}

enum AgentTokenUsageReader {
    static func readHelper(for tool: AgentTool, snapshot: AgentWindowBridgePayload) -> AgentTokenUsage? {
        guard let reading = snapshot.unambiguousContext(for: tool.rawValue) else { return nil }
        return AgentTokenUsage(headline: reading.headline, percentUsed: reading.percentUsed,
            detail: "Visible context in one agent window, read by DynaMac Helper",
            source: .accessibility, observedAt: snapshot.observedAt)
    }

    @MainActor static func usageFromMCP(tool: AgentTool) -> AgentTokenUsage? {
        let sessions = AgentStatusBridge.recentSessions(for: tool)
        guard sessions.count == 1, let session = sessions.first else { return nil }
        return usageFromMCP(session: session)
    }

    static func usageFromMCP(session: AgentReportedStatus) -> AgentTokenUsage? {
        if session.usageSource == "claudeTranscript" {
            // A measured token count becomes a percentage only when the window size is known.
            let setting = ClaudeContextWindow(rawValue: Defaults[.claudeContextWindow]) ?? .auto
            guard let tokens = session.contextTokens, let used = setting.percentUsed(tokens: tokens),
                  let observed = session.usageObservedAt,
                  (-5...1800).contains(Date().timeIntervalSince(observed)) else { return nil }
            return AgentTokenUsage(headline: "\(used)% context", percentUsed: used,
                detail: "Measured from this session's last request (\(setting.label) window)", source: .mcp, observedAt: observed)
        }
        guard session.usageSource == "claudeCodeStatusLine" || AgentStatusFreshness.isFresh(session.updatedAt) else { return nil }
        let local = session.usageSource == "codexSession"
        // Claude Code's status line records context only when a response arrives, so it stays
        // valid for ten minutes after that reading even while the row's own heartbeat ticks on.
        let statusLine = session.usageSource == "claudeCodeStatusLine"
        let observed = (local || statusLine) ? session.usageObservedAt : session.updatedAt
        guard let observed else { return nil }
        if statusLine {
            guard (-5...600).contains(Date().timeIntervalSince(observed)) else { return nil }
        } else {
            guard AgentStatusFreshness.isFresh(observed) else { return nil }
        }
        guard let reading = AgentContextReading.reported(percentUsed: session.usagePercent, label: session.usageLabel) else { return nil }
        return AgentTokenUsage(headline: reading.headline, percentUsed: reading.percentUsed,
            detail: local ? "Latest context token count from this exact Codex thread's local telemetry" : statusLine ? "Context reported by this session's Claude Code status line" : "Reported by this session via LIVE MCP",
            source: local ? .codexSession : .mcp, observedAt: observed)
    }

}
