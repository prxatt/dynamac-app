//
//  AgentWindowActivity.swift
//  Dynamac — extract *what* agents are doing from window titles + Accessibility.
//

import AppKit
import Foundation

enum AgentWindowActivity {
    struct Hint: Equatable {
        /// High-confidence “agent is generating”.
        var isLive: Bool
        /// Best human work label (file, task, project) — never “In focus”.
        var workTitle: String?
        /// Short status chip (Working / Composer / Idle).
        var statusChip: String?
        /// Full raw first window title for debugging/detail.
        var rawTitle: String?
    }

    static func hint(for tool: AgentTool, hosts: [AgentWindowBridgePayload.Host]) -> Hint {
        let windows = hosts.filter { $0.tool == tool.rawValue }.flatMap(\.windows)
        let titles = windows.map(\.title).filter { !$0.isEmpty }
        // With multiple windows, withhold activity rather than guessing which window is generating.
        return Hint(isLive: windows.count == 1 && windows.contains(where: \.isGenerating),
                    workTitle: bestWorkLabel(from: titles, tool: tool),
                    statusChip: titles.isEmpty ? nil : "Open", rawTitle: windows.count == 1 ? titles.first : nil)
    }

    /// Prefer file names / task-like titles over generic app chrome.
    private static func bestWorkLabel(from titles: [String], tool: AgentTool) -> String? {
        let cleaned = titles
            .map { cleanTitle($0, tool: tool) }
            .filter { !$0.isEmpty }
            .filter { !isUselessTitle($0, tool: tool) }

        if cleaned.isEmpty {
            return nil
        }

        if let file = cleaned.first(where: { looksLikeFileOrPath($0) }) {
            return truncate(file, max: 48)
        }
        let best = cleaned.max(by: { $0.count < $1.count }) ?? cleaned[0]
        return truncate(best, max: 48)
    }

    /// Public helper for UI + status board.
    static func cleanDisplayTitle(_ raw: String, tool: AgentTool) -> String {
        let cleaned = cleanTitle(raw, tool: tool)
        guard !cleaned.isEmpty, !isUselessTitle(cleaned, tool: tool) else { return "" }
        return truncate(cleaned, max: 48)
    }

    /// Strip app suffix but keep project/file text for display.
    static func stripAppChrome(_ raw: String, tool: AgentTool) -> String {
        let cleaned = cleanTitle(raw, tool: tool)
        guard !cleaned.isEmpty,
              !isAppChrome(cleaned, tool: tool),
              !isUselessTitle(cleaned, tool: tool)
        else { return "" }
        return truncate(cleaned, max: 48)
    }

    private static func cleanTitle(_ raw: String, tool: AgentTool) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // Strip trailing "— Cursor" / "— Claude" chrome.
        for sep in [" — ", " – ", " - ", " | ", " · "] {
            if let r = s.range(of: sep) {
                let left = String(s[..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
                let right = String(s[r.upperBound...]).trimmingCharacters(in: .whitespaces)
                // Keep the more informative side.
                if looksLikeFileOrPath(left) { return left }
                if looksLikeFileOrPath(right) { return right }
                if isAppChrome(right, tool: tool) { return left }
                if isAppChrome(left, tool: tool) { return right }
                s = left.count >= right.count ? left : right
            }
        }
        // Cursor often: "filename — workspace (Workspace)"
        if s.hasSuffix(")") {
            if let open = s.lastIndex(of: "(") {
                let outer = String(s[..<open]).trimmingCharacters(in: .whitespaces)
                if !outer.isEmpty { s = outer }
            }
        }
        return s
    }

    private static func isUselessTitle(_ s: String, tool: AgentTool) -> Bool {
        if AgentsStatusBoard.isGenericStatusLabel(s) { return true }
        let lower = s.lowercased()
        if isAppChrome(s, tool: tool) { return true }
        let junk = [
            "in focus", "focus", "untitled", "new tab", "new chat", "loading",
            "welcome", "home", "settings", "preferences",
        ]
        return junk.contains(where: { lower == $0 || lower.hasPrefix($0 + " ") })
    }

    private static func isAppChrome(_ s: String, tool: AgentTool) -> Bool {
        let lower = s.lowercased()
        let names = [tool.rawValue.lowercased(), "cursor", "claude", "codex", "openai", "chatgpt"]
        return names.contains(where: { lower == $0 })
    }

    private static func looksLikeFileOrPath(_ s: String) -> Bool {
        if s.contains("/") { return true }
        let ext = (s as NSString).pathExtension.lowercased()
        let known: Set<String> = [
            "swift", "ts", "tsx", "js", "jsx", "py", "md", "json", "html", "css",
            "go", "rs", "c", "cpp", "h", "m", "mm", "rb", "java", "kt", "txt",
            "yml", "yaml", "toml", "sh", "vue", "svelte", "scss", "sql",
        ]
        return known.contains(ext)
    }

    private static func truncate(_ s: String, max: Int) -> String {
        DynamacTextSanitize.truncateAtWordBoundary(s, maxChars: max, ellipsis: true)
    }

    /// Distinct project / window labels for multi-row agent UI (one per open window).
    static func distinctContextLabels(for tool: AgentTool, hosts: [AgentWindowBridgePayload.Host]) -> [String] {
        var labels: [String] = []
        for raw in hosts.filter({ $0.tool == tool.rawValue }).flatMap(\.windows).map(\.title) {
            let label = contextLabel(from: raw, tool: tool)
            if !label.isEmpty, !labels.contains(where: { $0.caseInsensitiveCompare(label) == .orderedSame }) { labels.append(label) }
        }
        return labels
    }

    private static func contextLabel(from raw: String, tool: AgentTool) -> String {
        if let workspace = workspaceLabel(from: raw, tool: tool), !workspace.isEmpty {
            return workspace
        }
        let cleaned = cleanTitle(raw, tool: tool)
        guard !cleaned.isEmpty, !isUselessTitle(cleaned, tool: tool) else { return "" }
        if looksLikeFileOrPath(cleaned) {
            return (cleaned as NSString).deletingPathExtension
        }
        return cleaned
    }

    private static func workspaceLabel(from raw: String, tool: AgentTool) -> String? {
        for sep in [" — ", " – ", " - ", " | ", " · "] {
            guard let range = raw.range(of: sep) else { continue }
            let right = String(raw[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            if let label = normalizedWorkspaceSegment(right, tool: tool), !label.isEmpty {
                return label
            }
        }
        return nil
    }

    /// First non-file, non-app-chrome segment after the filename separator.
    private static func normalizedWorkspaceSegment(_ segment: String, tool: AgentTool) -> String? {
        for part in splitTitleSegments(segment) {
            var name = part
                .replacingOccurrences(of: "(Workspace)", with: "")
                .trimmingCharacters(in: .whitespaces)
            if name.hasSuffix(")"), let open = name.lastIndex(of: "(") {
                name = String(name[..<open]).trimmingCharacters(in: .whitespaces)
            }
            guard !name.isEmpty, !looksLikeFileOrPath(name), !isAppChrome(name, tool: tool) else { continue }
            return name
        }
        return nil
    }

    private static func splitTitleSegments(_ raw: String) -> [String] {
        let seps = [" — ", " – ", " - ", " | ", " · "]
        var parts = [raw.trimmingCharacters(in: .whitespaces)]
        for sep in seps {
            var next: [String] = []
            for part in parts {
                if part.contains(sep) {
                    next.append(contentsOf: part.components(separatedBy: sep).map {
                        $0.trimmingCharacters(in: .whitespaces)
                    })
                } else {
                    next.append(part)
                }
            }
            parts = next
        }
        return parts.filter { !$0.isEmpty }
    }

}
