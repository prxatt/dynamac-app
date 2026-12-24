import AppKit
import ApplicationServices
import Foundation

/// Read-only, allowlisted AX work. No screen capture, text entry, window actions or AX writes.
final class AgentWindowReader {
    private let queue = DispatchQueue(label: "com.dynamac.helper.agent-windows", qos: .utility)
    private let lock = NSLock()
    private var inFlight = false

    func read(reply: @escaping (String) -> Void) {
        guard AXIsProcessTrusted() else { reply(encode(.init(status: .permissionRequired))); return }
        lock.lock()
        guard !inFlight else { lock.unlock(); reply(encode(.init(status: .busy))); return }
        inFlight = true
        lock.unlock()
        queue.async {
            defer { self.lock.lock(); self.inFlight = false; self.lock.unlock() }
            reply(self.encode(self.scan()))
        }
    }

    private func encode(_ value: AgentWindowBridgePayload) -> String {
        guard let data = try? JSONEncoder().encode(value), data.count <= 32_768,
              let json = String(data: data, encoding: .utf8) else { return "{}" }
        return json
    }

    private func scan() -> AgentWindowBridgePayload {
        let deadline = ProcessInfo.processInfo.systemUptime + 2
        var hosts: [AgentWindowBridgePayload.Host] = []
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && !$0.isTerminated }
        for app in apps {
            guard let bid = app.bundleIdentifier,
                  let tool = AgentWindowBridgePayload.bundleIDs.first(where: { $0.value.contains(bid) })?.key else { continue }
            guard hosts.count < 6, before(deadline) else { return .init(status: .timedOut) }
            let element = AXUIElementCreateApplication(app.processIdentifier)
            guard let windows = array(element, kAXWindowsAttribute, limit: 5, deadline: deadline) else { continue }
            // Too many windows is ambiguous, never attach a partial reading to a tool.
            guard windows.count <= 4 else { continue }
            var summaries: [AgentWindowBridgePayload.Window] = []
            for window in windows {
                guard before(deadline) else { return .init(status: .timedOut) }
                var nodes = 0
                var title = String((string(window, kAXTitleAttribute, deadline: deadline) ?? "").prefix(240))
                var labels: [String] = []
                var webTitles: [String] = []
                var complete = true
                _ = walk(window, tool: tool, depth: 0, inStatusArea: false, deadline: deadline, nodes: &nodes,
                         labels: &labels, webTitles: &webTitles, complete: &complete)
                if tool == "Claude", Set(webTitles).count == 1, let webTitle = webTitles.first { title = String(webTitle.prefix(240)) }
                let context = AgentWindowBridgePayload.contextLabel(from: labels, complete: complete && nodes < 250 && before(deadline))
                let live = labels.contains { AgentWindowScanPolicy.generationControl($0) }
                summaries.append(.init(title: title, isGenerating: live, contextLabel: context))
            }
            if !summaries.isEmpty { hosts.append(.init(tool: tool, bundleIdentifier: bid, pid: app.processIdentifier, windows: summaries)) }
        }
        guard AXIsProcessTrusted() else { return .init(status: .permissionRequired) }
        guard before(deadline) else { return .init(status: .timedOut) }
        return .init(status: .ready, hosts: hosts)
    }

    private func before(_ deadline: TimeInterval) -> Bool { ProcessInfo.processInfo.systemUptime < deadline }

    private func string(_ element: AXUIElement, _ key: String, deadline: TimeInterval) -> String? {
        guard before(deadline) else { return nil }
        AXUIElementSetMessagingTimeout(element, 0.08)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        let raw = (value as? String) ?? (key == kAXURLAttribute ? (value as? URL)?.absoluteString : nil)
        guard let text = raw, text.count <= 240 else { return nil }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func array(_ element: AXUIElement, _ key: String, limit: Int, deadline: TimeInterval) -> [AXUIElement]? {
        guard before(deadline) else { return nil }
        AXUIElementSetMessagingTimeout(element, 0.08)
        var value: CFArray?
        let result = AXUIElementCopyAttributeValues(element, key as CFString, 0, limit, &value)
        // A leaf has no children. A failed read is different from an empty subtree.
        if result == .attributeUnsupported || result == .noValue { return [] }
        guard result == .success else { return nil }
        return value as? [AXUIElement]
    }

    private func walk(_ element: AXUIElement, tool: String, depth: Int, inStatusArea: Bool, deadline: TimeInterval,
                      nodes: inout Int, labels: inout [String], webTitles: inout [String], complete: inout Bool) -> Bool {
        guard depth <= 24, nodes < 250, before(deadline) else { complete = false; return false }
        nodes += 1
        guard let role = string(element, kAXRoleAttribute, deadline: deadline) else { complete = false; return false }
        let description = string(element, kAXDescriptionAttribute, deadline: deadline) ?? ""
        guard string(element, kAXSubroleAttribute, deadline: deadline) != "AXSecureTextField" else { return false }
        // Never inspect input-field contents or descendants, including secure input.
        guard !["AXTextField", "AXTextArea", "AXComboBox", "AXSecureTextField"].contains(role) else {
            return AgentWindowScanPolicy.isComposerInput(role: role, description: description)
        }
        let title = role == "AXStaticText" ? "" : string(element, kAXTitleAttribute, deadline: deadline) ?? ""
        if tool == "Claude" {
            let url = role == "AXWebArea" ? string(element, kAXURLAttribute, deadline: deadline) : nil
            if AgentWindowScanPolicy.skipsClaudeSubtree(role: role, label: description, url: url)
                || AgentWindowScanPolicy.skipsClaudeSubtree(role: role, label: title, url: url) { return false }
            if role == "AXWebArea", !title.isEmpty, !title.hasPrefix("file://") { webTitles.append(title) }
        }
        let statusArea = inStatusArea || role == "AXStatusBar"
        let indicator = ["AXButton", "AXMenuButton", "AXPopUpButton", "AXProgressIndicator", "AXStatusBar"].contains(role)
        // Conversation body text is not a trustworthy context meter or generation control.
        if indicator || (statusArea && role == "AXStaticText") {
            var keys = [kAXTitleAttribute, kAXDescriptionAttribute, kAXHelpAttribute]
            if statusArea && role == "AXStaticText" { keys.append(kAXValueAttribute) }
            for key in keys {
                if let text = string(element, key, deadline: deadline), !text.isEmpty {
                    labels.append(AgentWindowScanPolicy.contextControl(text))
                }
            }
        }
        // One sentinel child detects truncation without traversing a larger tree.
        guard let children = array(element, kAXChildrenAttribute, limit: 25, deadline: deadline) else { complete = false; return false }
        if children.count > 24 { complete = false }
        var composer = false
        var localButtons: [String] = []
        // Electron places the composer after its chat area. Visit chrome from
        // the end so a long conversation cannot exhaust the activity budget.
        let ordered = tool == "Claude" ? Array(children.prefix(24).reversed()) : Array(children.prefix(24))
        for child in ordered {
            composer = walk(child, tool: tool, depth: depth + 1, inStatusArea: statusArea, deadline: deadline,
                            nodes: &nodes, labels: &labels, webTitles: &webTitles, complete: &complete) || composer
            if tool == "Claude", string(child, kAXRoleAttribute, deadline: deadline) == "AXButton" {
                localButtons.append(string(child, kAXTitleAttribute, deadline: deadline) ?? string(child, kAXDescriptionAttribute, deadline: deadline) ?? "")
            }
        }
        if composer && localButtons.contains(where: { AgentWindowScanPolicy.generationControl($0, besideComposer: true) }) {
            labels.append("Stop response")
        }
        return composer
    }
}
