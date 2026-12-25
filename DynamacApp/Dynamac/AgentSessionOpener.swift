//
//  AgentSessionOpener.swift
//  Take the user to the chat an agent row stands for, in the agent's own app.
//
//  Each app is asked in its own language: Codex has a thread link, Claude has code links, Cursor opens a
//  workspace link. Whatever the link does, the app is always brought forward, so a click never does nothing.
//

import AppKit
import os

@MainActor
enum AgentSessionOpener {
    static func open(_ snap: AgentStatusSnapshot) {
        let key = snap.sessionStorageKey ?? ""
        let tail = key.components(separatedBy: "::").last ?? ""
        let sessionID = UUID(uuidString: tail) != nil ? tail : nil
        let workspace = AgentStatusBridge.session(forStorageKey: key)?.workspace
        let tool = snap.tool
        let log = Logger(subsystem: "com.dynamac.app", category: "agents")
        log.notice("open \(tool.rawValue, privacy: .public) key=\(key.isEmpty ? "none" : "session", privacy: .public) state=\(snap.state.label, privacy: .public)")
        let url = deepLink(tool: tool, needsYou: snap.state == .needsYou, sessionID: sessionID, workspace: workspace)
        let bundleID = NSWorkspace.shared.runningApplications.first(where: { tool.matches(app: $0) })?.bundleIdentifier
            ?? tool.bundleIdentifiers[0]
        Task { @MainActor in
            // The helper opens it the way Terminal's `open` does, which brings the app forward from anywhere.
            // Dynamac's own sandboxed request is only the fallback.
            let done = await XPCHelperClient.shared.openAgentLink(url, bundleID: bundleID)
            log.notice("open: helper result \(done, privacy: .public) link=\(url?.scheme ?? "none", privacy: .public)")
            guard !done else { return }
            if let url {
                let configuration = NSWorkspace.OpenConfiguration()
                configuration.activates = true
                NSWorkspace.shared.open(url, configuration: configuration) { _, error in
                    if error != nil { Task { @MainActor in activateApp(for: tool) } }
                }
            } else {
                activateApp(for: tool)
            }
        }
    }

    /// Pure so it can be tested.
    static func deepLink(tool: AgentTool, needsYou: Bool, sessionID: String?, workspace: String?) -> URL? {
        switch tool {
        case .claude:
            if needsYou { return URL(string: "claude://code/needs-input?source=desktop_action") }
            guard let sessionID else { return nil }
            return URL(string: "claude://code/continue?session=\(sessionID)&source=desktop_action")
        case .codex:
            guard let sessionID else { return nil }
            return URL(string: "codex://threads/\(sessionID)")
        case .cursor:
            guard let workspace, workspace.hasPrefix("/") else { return nil }
            var allowed = CharacterSet.urlPathAllowed
            allowed.remove(charactersIn: "?#")
            guard let encoded = workspace.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
            return URL(string: "cursor://file\(encoded)")
        }
    }

    /// `NSRunningApplication.activate` does nothing for an app that is not frontmost (Dynamac never is), so the
    /// app is "opened" instead, which brings it forward and raises its windows.
    private static func activateApp(for tool: AgentTool) {
        guard let app = NSWorkspace.shared.runningApplications.first(where: { tool.matches(app: $0) }),
              let bundleURL = app.bundleURL else {
            Logger(subsystem: "com.dynamac.app", category: "agents").notice("open: app not found for \(tool.rawValue, privacy: .public)")
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: bundleURL, configuration: configuration)
    }
}
