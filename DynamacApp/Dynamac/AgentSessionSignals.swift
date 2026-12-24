//
//  AgentSessionSignals.swift
//  Detect active agent generation without relying on window titles alone.
//

import ApplicationServices
import Foundation

enum AgentSessionSignals {
    private static let queue = DispatchQueue(label: "com.dynamac.app.agent-session-signals", qos: .utility)
    private static let lock = NSLock()
    private static var cache: [pid_t: Bool] = [:]

    private static let maxDepth = 4
    private static let maxChildren = 10
    private static let maxNodes = 60

    private static let activeSubstrings = [
        "stop generating",
        "stop response",
        "cancel generation",
        "generating response",
        "generating…",
        "generating...",
        "is generating",
        "is thinking",
        "working on your request",
        "applying changes",
    ]

    static func cachedIsActive(pid: pid_t) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return cache[pid] ?? false
    }

    static func refreshCache(pids: [pid_t]) async {
        let unique = Array(Set(pids.filter { $0 > 0 }))
        guard AXIsProcessTrusted(), !unique.isEmpty else {
            lock.lock()
            cache = [:]
            lock.unlock()
            return
        }

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            queue.async {
                var next: [pid_t: Bool] = [:]
                for pid in unique {
                    next[pid] = scan(pid: pid)
                }
                lock.lock()
                cache = next
                lock.unlock()
                continuation.resume()
            }
        }
    }

    private static func scan(pid: pid_t) -> Bool {
        var nodesVisited = 0
        let appEl = AXUIElementCreateApplication(pid)
        return walk(element: appEl, depth: 0, nodes: &nodesVisited)
    }

    private static func walk(element: AXUIElement, depth: Int, nodes: inout Int) -> Bool {
        guard depth <= maxDepth, nodes < maxNodes else { return false }
        nodes += 1

        for key in [
            kAXTitleAttribute as String,
            kAXDescriptionAttribute as String,
            kAXValueAttribute as String,
        ] {
            if let text = copyString(element, key), matchesActiveGeneration(text) {
                return true
            }
        }

        guard let children = copyAttribute(element, kAXChildrenAttribute as String) as? [AXUIElement] else {
            return false
        }
        for child in children.prefix(maxChildren) {
            if walk(element: child, depth: depth + 1, nodes: &nodes) {
                return true
            }
        }
        return false
    }

    private static func matchesActiveGeneration(_ raw: String) -> Bool {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard lower.count >= 8 else { return false }
        return activeSubstrings.contains { lower.contains($0) }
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
