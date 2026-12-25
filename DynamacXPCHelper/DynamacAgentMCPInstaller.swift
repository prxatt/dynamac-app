//
//  DynamacAgentMCPInstaller.swift
//  Non-sandboxed file setup for Cursor / Claude / Codex MCP (runs inside XPC helper).
//
//  Idempotent across Dynamac reinstalls:
//  - Syncs the MCP package in place (no rm -rf of a live server tree).
//  - Stable launcher at ~/.dynamac/bin/dynamac-status-mcp so agent approvals survive updates.
//  - Rewrites Cursor / Claude / Codex configs only when missing or pointing at the wrong path.
//

import Foundation
#if canImport(Darwin)
import Darwin
#endif

enum DynamacAgentMCPInstaller {
    struct Result {
        var success: Bool
        var message: String
    }

    static func isConfigured() -> Bool {
        cursorConfigured || claudeConfigured || codexConfigured
    }

    /// Per-agent LIVE MCP presence (for sandboxed UI via XPC).
    static func connectionFlags() -> (cursor: Bool, claude: Bool, codex: Bool) {
        (cursorConfigured, claudeConfigured, codexConfigured)
    }

    static func readAgentStatusJSON() -> String? {
        let url = home.appendingPathComponent(".dynamac/agent-status.json")
        return try? String(contentsOf: url, encoding: .utf8)
    }

    static func install(bundledMCPDirectory: String, statusFilePath: String) -> Result {
        let fm = FileManager.default
        guard fm.fileExists(atPath: bundledMCPDirectory) else {
            return Result(success: false, message: "Bundled MCP folder not found.")
        }
        guard mcpDependenciesReady(at: bundledMCPDirectory) else {
            return Result(
                success: false,
                message: "LIVE status MCP dependencies are missing from this Dynamac build. Reinstall Dynamac."
            )
        }

        do {
            try syncMCPPackage(from: bundledMCPDirectory, to: installRoot)

            guard mcpDependenciesReady(at: installRoot.path) else {
                return Result(
                    success: false,
                    message: "MCP server dependencies did not copy correctly. Reinstall Dynamac."
                )
            }

            let runScript = installRoot.appendingPathComponent("run.sh")
            guard fm.fileExists(atPath: runScript.path) else {
                return Result(success: false, message: "MCP launcher missing after copy.")
            }
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: runScript.path)
            try writeStableLauncher(runScriptPath: runScript.path)

            let statusURL = URL(fileURLWithPath: statusFilePath)
            try fm.createDirectory(at: statusURL.deletingLastPathComponent(), withIntermediateDirectories: true)

            let wroteCursor = try mergeCursorConfig(statusFilePath: statusFilePath)
            let wroteClaude = try mergeClaudeConfig(statusFilePath: statusFilePath)
            let wroteCodex = try mergeCodexConfig(statusFilePath: statusFilePath)
            try installCursorRule()
            let wroteClaudeCode = try mergeClaudeCodeSettings()

            var targets = ["Cursor", "Claude"]
            if FileManager.default.fileExists(atPath: codexConfigURL.path)
                || FileManager.default.fileExists(atPath: codexConfigURL.deletingLastPathComponent().path)
            {
                targets.append("Codex / ChatGPT")
            }

            let configChanged = wroteCursor || wroteClaude || wroteCodex || wroteClaudeCode
            if configChanged {
                return Result(
                    success: true,
                    message: "LIVE status enabled for \(targets.joined(separator: ", ")). Quit and reopen those apps once (first-time / repair only)."
                )
            }
            return Result(
                success: true,
                message: "LIVE status already wired for \(targets.joined(separator: ", ")). Agent MCP configs were left untouched so approvals stay valid."
            )
        } catch {
            return Result(success: false, message: error.localizedDescription)
        }
    }

    // MARK: - Paths

    /// Real user home — never the app sandbox container.
    private static var home: URL {
        #if canImport(Darwin)
        if let pw = getpwuid(getuid()), pw.pointee.pw_dir != nil {
            return URL(fileURLWithPath: String(cString: pw.pointee.pw_dir), isDirectory: true)
        }
        #endif
        let user = NSUserName()
        if !user.isEmpty {
            return URL(fileURLWithPath: "/Users/\(user)", isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    private static var installRoot: URL {
        home
            .appendingPathComponent(".dynamac/mcp/dynamac-status-mcp", isDirectory: true)
    }

    /// Stable entry agents should keep forever — never changes across Dynamac reinstalls.
    private static var stableLauncherURL: URL {
        home.appendingPathComponent(".dynamac/bin/dynamac-status-mcp")
    }

    private static var cursorConfigURL: URL {
        home.appendingPathComponent(".cursor/mcp.json")
    }

    private static var claudeConfigURL: URL {
        home.appendingPathComponent("Library/Application Support/Claude/claude_desktop_config.json")
    }

    private static var codexConfigURL: URL {
        home.appendingPathComponent(".codex/config.toml")
    }

    private static var cursorRulesDir: URL {
        home.appendingPathComponent(".cursor/rules", isDirectory: true)
    }

    private static var acceptedCommands: Set<String> {
        [
            stableLauncherURL.path,
            installRoot.appendingPathComponent("run.sh").path
        ]
    }

    private static var cursorConfigured: Bool {
        guard let root = readJSONObject(at: cursorConfigURL),
              let servers = root["mcpServers"] as? [String: Any],
              let entry = servers["dynamac-status"]
        else { return false }
        return entryIsOK(entry, statusFilePath: home.appendingPathComponent(".dynamac/agent-status.json").path)
    }

    private static var claudeConfigured: Bool {
        guard let root = readJSONObject(at: claudeConfigURL),
              let servers = root["mcpServers"] as? [String: Any],
              let entry = servers["dynamac-status"]
        else { return false }
        return entryIsOK(entry, statusFilePath: home.appendingPathComponent(".dynamac/agent-status.json").path)
    }

    private static var codexConfigured: Bool {
        guard let text = try? String(contentsOf: codexConfigURL, encoding: .utf8) else { return false }
        return codexBlockOK(text, statusFilePath: home.appendingPathComponent(".dynamac/agent-status.json").path)
    }

    // MARK: - Package sync + stable launcher

    /// Overlay copy into an existing destination — never `removeItem` the live MCP tree first.
    private static func syncMCPPackage(from bundled: String, to destination: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)

        let staging = destination.deletingLastPathComponent()
            .appendingPathComponent(".dynamac-mcp-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: staging) }

        try fm.copyItem(atPath: bundled, toPath: staging.path)

        if !fm.fileExists(atPath: destination.path) {
            try fm.moveItem(at: staging, to: destination)
            return
        }

        // Copy each top-level item into place (replace files, keep directory inode).
        let contents = try fm.contentsOfDirectory(
            at: staging,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        for item in contents {
            let target = destination.appendingPathComponent(item.lastPathComponent)
            if fm.fileExists(atPath: target.path) {
                try fm.removeItem(at: target)
            }
            try fm.copyItem(at: item, to: target)
        }
    }

    private static func writeStableLauncher(runScriptPath: String) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: stableLauncherURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let body = """
        #!/bin/bash
        # Stable Dynamac LIVE MCP entry — agent configs should point here forever.
        set -euo pipefail
        exec "\(runScriptPath)" "$@"
        """
        try body.write(to: stableLauncherURL, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stableLauncherURL.path)
    }

    // MARK: - Config writers (skip when already correct)

    private static func entryIsOK(_ entry: Any, statusFilePath: String) -> Bool {
        guard let dict = entry as? [String: Any],
              let command = dict["command"] as? String,
              acceptedCommands.contains(command)
        else { return false }
        let env = dict["env"] as? [String: Any] ?? [:]
        guard let status = env["DYNAMAC_STATUS_PATH"] as? String else { return false }
        return status == statusFilePath
    }

    private static func codexBlockOK(_ text: String, statusFilePath: String) -> Bool {
        guard text.contains("[mcp_servers.dynamac-status]") else { return false }
        guard text.contains(statusFilePath) else { return false }
        if acceptedCommands.contains(where: { text.contains($0) }) { return true }
        return text.contains("dynamac-status-mcp/index.mjs")
    }

    /// Returns true when the file was written.
    @discardableResult
    private static func mergeCursorConfig(statusFilePath: String) throws -> Bool {
        var root = readJSONObject(at: cursorConfigURL) ?? [:]
        var servers = root["mcpServers"] as? [String: Any] ?? [:]
        if let existing = servers["dynamac-status"], entryIsOK(existing, statusFilePath: statusFilePath) {
            return false
        }
        servers["dynamac-status"] = mcpEntry(statusFilePath: statusFilePath)
        root["mcpServers"] = servers
        try writeJSONObject(root, to: cursorConfigURL)
        return true
    }

    @discardableResult
    private static func mergeClaudeConfig(statusFilePath: String) throws -> Bool {
        var root = readJSONObject(at: claudeConfigURL) ?? [:]
        var servers = root["mcpServers"] as? [String: Any] ?? [:]
        if let existing = servers["dynamac-status"], entryIsOK(existing, statusFilePath: statusFilePath) {
            return false
        }
        servers["dynamac-status"] = mcpEntry(statusFilePath: statusFilePath)
        root["mcpServers"] = servers
        try writeJSONObject(root, to: claudeConfigURL)
        return true
    }

    /// Claude Code reports work, needs-you, finish and plan limits through hooks and its status line. They run
    /// through the stable launcher, which finds Node when the hook fires, so a moved or removed Node cannot
    /// silently stop them (a hard-coded Node path did exactly that). Only our own entries are touched, and a
    /// settings file that cannot be parsed is left alone.
    @discardableResult
    private static func mergeClaudeCodeSettings() throws -> Bool {
        let url = home.appendingPathComponent(".claude/settings.json")
        var root: [String: Any] = [:]
        if FileManager.default.fileExists(atPath: url.path) {
            guard let existing = readJSONObject(at: url) else { return false }
            root = existing
        }
        let launcher = stableLauncherURL.path
        let hookCommand = "\(launcher) claude-code-hook.mjs"
        var changed = false
        var hooks = root["hooks"] as? [String: Any] ?? [:]
        for event in ["UserPromptSubmit", "PreToolUse", "PostToolUse", "Notification", "Stop", "SessionEnd"] {
            var groups = hooks[event] as? [[String: Any]] ?? []
            var found = false
            for g in groups.indices {
                var inner = groups[g]["hooks"] as? [[String: Any]] ?? []
                for h in inner.indices {
                    guard let command = inner[h]["command"] as? String, command.contains("claude-code-hook.mjs") else { continue }
                    found = true
                    if command != hookCommand { inner[h]["command"] = hookCommand; changed = true }
                }
                groups[g]["hooks"] = inner
            }
            if !found {
                groups.append(["hooks": [["type": "command", "command": hookCommand]]])
                changed = true
            }
            hooks[event] = groups
        }
        root["hooks"] = hooks
        let statusCommand = "\(launcher) claude-code-statusline.mjs"
        let current = (root["statusLine"] as? [String: Any])?["command"] as? String
        if current == nil || current!.contains("claude-code-statusline.mjs") {
            if current != statusCommand {
                root["statusLine"] = ["type": "command", "command": statusCommand]
                changed = true
            }
        }
        guard changed else { return false }
        try writeJSONObject(root, to: url)
        return true
    }

    /// ChatGPT desktop / Codex reads `~/.codex/config.toml` `[mcp_servers.*]`.
    @discardableResult
    private static func mergeCodexConfig(statusFilePath: String) throws -> Bool {
        try fmCreateDir(codexConfigURL.deletingLastPathComponent())
        let existing = (try? String(contentsOf: codexConfigURL, encoding: .utf8)) ?? ""
        if codexBlockOK(existing, statusFilePath: statusFilePath) {
            try installCodexAgentsInstruction()
            return false
        }
        let command = escapeTomlString(stableLauncherURL.path)
        let block = """
        [mcp_servers.dynamac-status]
        command = "\(command)"
        args = []
        enabled = true
        startup_timeout_sec = 20
        default_tools_approval_mode = "auto"

        [mcp_servers.dynamac-status.env]
        DYNAMAC_STATUS_PATH = "\(escapeTomlString(statusFilePath))"
        """
        let next = upsertTomlTable(existing: existing, tablePrefix: "mcp_servers.dynamac-status", block: block)
        try next.write(to: codexConfigURL, atomically: true, encoding: .utf8)
        try installCodexAgentsInstruction()
        return true
    }

    private static func installCodexAgentsInstruction() throws {
        let url = home.appendingPathComponent(".codex/AGENTS.md")
        try fmCreateDir(url.deletingLastPathComponent())
        let markerStart = "<!-- dynamac-live-status:start -->"
        let markerEnd = "<!-- dynamac-live-status:end -->"
        let section = """
        \(markerStart)
        # Dynamac LIVE status

        When the **dynamac-status** MCP server is available:

        1. At the start of each task, call `set_agent_status` with agent `Codex`, a short `task`, optional `file` and `workspace`, and `live: true`.
        2. When you know context/usage, also pass `usagePercent` (0–100) and optional `usageLabel` (e.g. "62% context") — Dynamac shows this automatically in the notch.
        3. Map ChatGPT → `Codex`. Map Composer / Auto → `Cursor`.
        4. For parallel agents in different repos, pass a distinct `workspace` (or `session`) per row.
        5. Update when focus changes; call `clear_agent_status` with the same `workspace` when done (or `all: true`).
        6. When `CODEX_THREAD_ID` is available, use its actual UUID as `session` on both set and clear calls. DynaMac can then read that exact thread's latest local context telemetry. Never guess a thread ID or substitute account quota for context usage.

        Do not skip these calls — Dynamac uses them as the primary LIVE status source.
        \(markerEnd)
        """
        let existing = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        let next: String
        if let start = existing.range(of: markerStart),
           let end = existing.range(of: markerEnd),
           start.lowerBound < end.upperBound {
            let updated = existing.replacingCharacters(in: start.lowerBound..<end.upperBound, with: section)
            if updated == existing { return }
            next = updated
        } else if existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            next = section + "\n"
        } else {
            next = existing.trimmingCharacters(in: .whitespacesAndNewlines) + "\n\n" + section + "\n"
        }
        try next.write(to: url, atomically: true, encoding: .utf8)
    }

    private static func escapeTomlString(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    /// Replace existing `[mcp_servers.dynamac-status]` (+ nested `.env`) or append.
    private static func upsertTomlTable(existing: String, tablePrefix: String, block: String) -> String {
        let lines = existing.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var out: [String] = []
        var i = 0
        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("[\(tablePrefix)") {
                i += 1
                while i < lines.count {
                    let next = lines[i].trimmingCharacters(in: .whitespaces)
                    if next.hasPrefix("[") && !next.hasPrefix("[\(tablePrefix)") {
                        break
                    }
                    i += 1
                }
                continue
            }
            out.append(line)
            i += 1
        }
        var text = out.joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            text += "\n\n"
        }
        text += block.trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
        return text
    }

    private static func mcpEntry(statusFilePath: String) -> [String: Any] {
        [
            "command": stableLauncherURL.path,
            "args": [] as [String],
            "env": [
                "DYNAMAC_STATUS_PATH": statusFilePath
            ]
        ]
    }

    private static func installCursorRule() throws {
        let ruleURL = cursorRulesDir.appendingPathComponent("dynamac-status.mdc")
        try fmCreateDir(cursorRulesDir)
        let body = """
        ---
        description: Report agent work to Dynamac notch HUD via dynamac-status MCP.
        alwaysApply: true
        ---

        # Dynamac LIVE status

        When the **dynamac-status** MCP server is available:

        1. At task start, call `set_agent_status` with agent (`Cursor` / `Claude` / `Codex`), a short `task`, optional `file` and `workspace`, and `live: true`.
        2. For Claude and Codex, when context/usage is known, pass `usagePercent` (0–100) and optional `usageLabel` so Dynamac can show usage automatically — no extra user setup.
        3. Map Composer / Auto → `Cursor`. Map ChatGPT → `Codex`.
        4. For parallel agents in different repos, pass a distinct `workspace` (or `session`) per row so Dynamac can show each one.
        5. Update again when focus changes.
        6. Call `clear_agent_status` with the same `workspace` when finished (or `all: true` to clear every session).

        Do not skip these calls — Dynamac uses them as the primary LIVE status source.
        """
        if let existing = try? String(contentsOf: ruleURL, encoding: .utf8), existing == body {
            return
        }
        try body.write(to: ruleURL, atomically: true, encoding: .utf8)
    }

    private static func readJSONObject(at url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return obj
    }

    private static func writeJSONObject(_ object: [String: Any], to url: URL) throws {
        try fmCreateDir(url.deletingLastPathComponent())
        let data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: url, options: .atomic)
    }

    private static func fmCreateDir(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    private static func mcpDependenciesReady(at directory: String) -> Bool {
        let root = directory as NSString
        let sdk = root.appendingPathComponent("node_modules/@modelcontextprotocol/sdk/package.json")
        let zod = root.appendingPathComponent("node_modules/zod/package.json")
        let lock = root.appendingPathComponent("node_modules/proper-lockfile/package.json")
        let fm = FileManager.default
        return fm.fileExists(atPath: sdk) && fm.fileExists(atPath: zod) && fm.fileExists(atPath: lock)
    }
}
