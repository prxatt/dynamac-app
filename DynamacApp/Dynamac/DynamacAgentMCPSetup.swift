//
//  DynamacAgentMCPSetup.swift
//  One-click LIVE agent status — installs bundled MCP into Cursor + Claude.
//

import Foundation

enum DynamacAgentMCPSetup {
    private static let configuredKey = "dynamacLiveStatusConfigured"

    struct InstallResult: Equatable {
        var success: Bool
        var message: String
    }

    static var statusFilePath: String {
        AgentStatusBridge.statusFileURL.path
    }

    static var bundledMCPDirectory: String? {
        let url = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Resources/dynamac-status-mcp", isDirectory: true)
        guard FileManager.default.fileExists(atPath: url.path),
              mcpDependenciesReady(at: url.path)
        else { return nil }
        return url.path
    }

    static func mcpDependenciesReady(at directory: String) -> Bool {
        let root = directory as NSString
        let sdk = root.appendingPathComponent("node_modules/@modelcontextprotocol/sdk/package.json")
        let zod = root.appendingPathComponent("node_modules/zod/package.json")
        let lock = root.appendingPathComponent("node_modules/proper-lockfile/package.json")
        let fm = FileManager.default
        return fm.fileExists(atPath: sdk) && fm.fileExists(atPath: zod) && fm.fileExists(atPath: lock)
    }

    static func isConfigured() async -> Bool {
        // Prefer live XPC check so a stale UserDefaults flag cannot hide a broken install.
        if await XPCHelperClient.shared.isAgentMCPConfigured() {
            UserDefaults.standard.set(true, forKey: configuredKey)
            return true
        }
        UserDefaults.standard.set(false, forKey: configuredKey)
        return false
    }

    static func install() async -> InstallResult {
        guard let bundlePath = bundledMCPDirectory else {
            return InstallResult(
                success: false,
                message: "LIVE status files are missing from this Dynamac build. Reinstall from dynamac.app."
            )
        }
        let result = await XPCHelperClient.shared.installAgentMCP(
            bundledMCPDirectory: bundlePath,
            statusFilePath: statusFilePath
        )
        if result.success {
            UserDefaults.standard.set(true, forKey: configuredKey)
        }
        return result
    }
}
