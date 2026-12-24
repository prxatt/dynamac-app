//
//  AgentLIVEConnect.swift
//  Per-agent LIVE MCP connection status + one-click / copy-paste helpers.
//

import AppKit
import Foundation
import Defaults

struct AgentLIVEConnectionStatus: Equatable {
    var cursor: Bool
    var claude: Bool
    var codex: Bool

    var anyConfigured: Bool { cursor || claude || codex }

    func isConfigured(_ tool: AgentTool) -> Bool {
        switch tool {
        case .cursor: return cursor
        case .claude: return claude
        case .codex: return codex
        }
    }

    var disconnectedTools: [AgentTool] {
        AgentTool.allCases.filter { !isConfigured($0) }
    }
}

enum AgentLIVEConnect {
    /// Prefer XPC (non-sandboxed) so Connect cards stay accurate in the app.
    static func refreshStatus() async -> AgentLIVEConnectionStatus {
        if let flags = await XPCHelperClient.shared.agentLIVEConnectionFlags() {
            return AgentLIVEConnectionStatus(
                cursor: flags.cursor,
                claude: flags.claude,
                codex: flags.codex
            )
        }
        // Fallback for previews / helper unavailable — may fail under sandbox.
        return AgentLIVEConnectionStatus(
            cursor: cursorConfiguredLocal,
            claude: claudeConfiguredLocal,
            codex: codexConfiguredLocal
        )
    }

    static var runScriptPath: String {
        let home = DynamacStorage.realUserHomeURL
        let stable = home.appendingPathComponent(".dynamac/bin/dynamac-status-mcp").path
        if FileManager.default.isExecutableFile(atPath: stable) {
            return stable
        }
        return home
            .appendingPathComponent(".dynamac/mcp/dynamac-status-mcp/run.sh")
            .path
    }

    static var statusFilePath: String {
        DynamacStorage.realUserHomeURL
            .appendingPathComponent(".dynamac/agent-status.json")
            .path
    }

    /// Prompt the user can paste into Cursor / Claude / Codex so the agent connects itself.
    static func pastePrompt(for tool: AgentTool) -> String {
        let run = runScriptPath
        let status = statusFilePath
        switch tool {
        case .cursor:
            return """
            Connect Dynamac LIVE status for this Cursor session.

            1) Ensure MCP server `dynamac-status` exists in ~/.cursor/mcp.json:
               command: \(run)
               env DYNAMAC_STATUS_PATH: \(status)
            2) Restart Cursor if you just added it.
            3) Call MCP tool `set_agent_status` now with:
               agent: "Cursor"
               task: short summary of what you are doing
               workspace: this project folder
               live: true
               (optional) usagePercent / usageLabel if known
            4) Call `clear_agent_status` with the same workspace when finished.

            Map Composer/Auto → Cursor. Do not skip these calls.
            """
        case .claude:
            return """
            Connect Dynamac LIVE status for this Claude session.

            1) Ensure MCP server `dynamac-status` exists in Claude Desktop config
               (~/Library/Application Support/Claude/claude_desktop_config.json):
               command: \(run)
               env DYNAMAC_STATUS_PATH: \(status)
            2) Quit and reopen Claude Desktop if you just added it.
            3) Call MCP tool `set_agent_status` now with:
               agent: "Claude"
               task: short summary of what you are doing
               workspace: this project folder
               live: true
               usagePercent: 0–100 when you know context usage (preferred)
               usageLabel: optional short label (e.g. "62% context")
               state: "working" while executing, "needsYou" only for a real pending user decision
               session: a stable identifier for this chat (reuse it on every call)
            4) Refresh your status during long tasks, at least every 60 seconds.
            5) Report state: "completed", live: false when the result is ready, then call
               `clear_agent_status` with the same workspace and session when finished.

            Report only real context telemetry. Do not estimate token counts or use account quota as context.

            Do not skip these calls — Dynamac shows LIVE work and usage in the Mac notch.
            """
        case .codex:
            return """
            Connect Dynamac LIVE status for this Codex / ChatGPT session.

            1) Ensure ~/.codex/config.toml has:
               [mcp_servers.dynamac-status]
               command = "\(run)"
               enabled = true
               default_tools_approval_mode = "auto"
               [mcp_servers.dynamac-status.env]
               DYNAMAC_STATUS_PATH = "\(status)"
            2) Fully quit and reopen ChatGPT / Codex if you just added it.
            3) Call MCP tool `set_agent_status` now with:
               agent: "Codex"
               task: short summary of what you are doing
               workspace: this project folder
               session: CODEX_THREAD_ID when available (use the actual thread UUID, never guess)
               live: true
               usagePercent: 0–100 when you know context usage (preferred)
               usageLabel: optional short label (e.g. "62% context")
            4) Call `clear_agent_status` with the same workspace and session when finished.

            A known Codex thread UUID lets DynaMac read that thread's latest local context telemetry automatically. Without it, only explicit usage reports qualify. Map ChatGPT → Codex. Do not skip these calls.
            """
        }
    }

    @discardableResult
    static func copyPastePrompt(for tool: AgentTool) -> String {
        let text = pastePrompt(for: tool)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        return text
    }

    // MARK: - Local probes (may fail in sandbox — XPC path preferred)

    private static var home: URL { DynamacStorage.realUserHomeURL }

    private static var cursorConfiguredLocal: Bool {
        guard let root = readJSON(home.appendingPathComponent(".cursor/mcp.json")),
              let servers = root["mcpServers"] as? [String: Any]
        else { return false }
        return servers["dynamac-status"] != nil
    }

    private static var claudeConfiguredLocal: Bool {
        let url = home.appendingPathComponent(
            "Library/Application Support/Claude/claude_desktop_config.json"
        )
        guard let root = readJSON(url),
              let servers = root["mcpServers"] as? [String: Any]
        else { return false }
        return servers["dynamac-status"] != nil
    }

    private static var codexConfiguredLocal: Bool {
        let url = home.appendingPathComponent(".codex/config.toml")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return false }
        return text.contains("[mcp_servers.dynamac-status]")
    }

    private static func readJSON(_ url: URL) -> [String: Any]? {
        guard let data = BoundedRead.data(at: url, maxBytes: 4_000_000),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return obj
    }
}

extension AgentTool {
    /// Defaults key helpers for notch preview filter.
    var previewDefaultsKey: Defaults.Key<Bool> {
        switch self {
        case .cursor: return .agentPreviewShowCursor
        case .claude: return .agentPreviewShowClaude
        case .codex: return .agentPreviewShowCodex
        }
    }

    var isPreviewEnabled: Bool {
        Defaults[previewDefaultsKey]
    }
}
