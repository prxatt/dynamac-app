//
//  AgentAXWebScanner.swift
//  Electron agent labels inside AXWebArea trees (Composer, agent chat, file tabs).
//

import ApplicationServices
import Foundation

enum AgentAXWebScanner {
    private static let agentPhrases = [
        "composer", "agent", "stop generating", "generating", "thinking",
        "working on", "auto mode", "agent mode", "cowork", "running",
    ]

    private static let maxDepth = 6
    private static let maxChildren = 20
    private static let maxNodes = 80

    static func collectLabels(pid: pid_t, tool: AgentTool, maxDepth: Int = AgentAXWebScanner.maxDepth) -> [String] {
        guard pid > 0, AXIsProcessTrusted() else { return [] }
        let appEl = AXUIElementCreateApplication(pid)
        var labels: [String] = []
        var nodesVisited = 0
        if let windows = copyAttribute(appEl, kAXWindowsAttribute as String) as? [AXUIElement] {
            for win in windows.prefix(6) {
                walk(element: win, depth: 0, maxDepth: maxDepth, tool: tool, into: &labels, nodes: &nodesVisited)
            }
        }
        walk(element: appEl, depth: 0, maxDepth: maxDepth, tool: tool, into: &labels, nodes: &nodesVisited)
        return dedupe(labels)
    }

    private static func walk(
        element: AXUIElement,
        depth: Int,
        maxDepth: Int,
        tool: AgentTool,
        into labels: inout [String],
        nodes: inout Int
    ) {
        guard depth <= maxDepth, labels.count < 48, nodes < maxNodes else { return }
        nodes += 1

        if let role = copyString(element, kAXRoleAttribute as String)?.lowercased(),
           role == "axwebarea" || role.contains("webarea") {
            scanWebArea(element, tool: tool, into: &labels, maxDepth: maxDepth - depth, nodes: &nodes)
        }

        for key in [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute] as [String] {
            if let text = copyString(element, key), isUsefulLabel(text, tool: tool) {
                labels.append(text)
            }
        }

        guard let children = copyAttribute(element, kAXChildrenAttribute as String) as? [AXUIElement] else {
            return
        }
        for child in children.prefix(maxChildren) {
            walk(element: child, depth: depth + 1, maxDepth: maxDepth, tool: tool, into: &labels, nodes: &nodes)
        }
    }

    private static func scanWebArea(
        _ webArea: AXUIElement,
        tool: AgentTool,
        into labels: inout [String],
        maxDepth: Int,
        nodes: inout Int
    ) {
        guard maxDepth > 0, nodes < maxNodes else { return }
        guard let children = copyAttribute(webArea, kAXChildrenAttribute as String) as? [AXUIElement] else {
            return
        }
        for child in children.prefix(maxChildren) {
            walk(element: child, depth: 0, maxDepth: maxDepth, tool: tool, into: &labels, nodes: &nodes)
        }
    }

    private static func isUsefulLabel(_ raw: String, tool: AgentTool) -> Bool {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 3, text.count < 180 else { return false }
        if AgentsStatusBoard.isGenericStatusLabel(text) { return false }

        let lower = text.lowercased()
        if AgentWindowActivity.cleanDisplayTitle(text, tool: tool).isEmpty == false {
            return true
        }
        if agentPhrases.contains(where: { lower.contains($0) }) { return true }
        if text.contains("/") || text.contains(".") { return true }
        return false
    }

    private static func dedupe(_ labels: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for label in labels {
            let key = label.lowercased()
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            out.append(label)
        }
        return out
    }

    private static func copyAttribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
        var value: AnyObject?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private static func copyString(_ element: AXUIElement, _ name: String) -> String? {
        guard let v = copyAttribute(element, name) as? String else { return nil }
        let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}
