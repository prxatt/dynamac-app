import Foundation

/// Only explicit completion events can create an unread result. Disappearance is not completion.
struct AgentCompletionLedger {
    private(set) var events: [String: Date] = [:]
    var acknowledged: [String: Date] = [:]

    mutating func replace(_ incoming: [String: Date], supersedingReports: [String: Date] = [:], now: Date = Date()) {
        events = Dictionary(uniqueKeysWithValues: incoming
            .filter { $0.value.timeIntervalSince1970 > 0 && $0.value.timeIntervalSince(now) <= 5 }
            .sorted { $0.value > $1.value }.prefix(128).map { ($0.key, $0.value) })
        // A reconnect can temporarily omit old results. Keep viewed watermarks
        // so the same result cannot become unread when its server returns.
        acknowledged = Dictionary(uniqueKeysWithValues: acknowledged
            .filter { $0.value.timeIntervalSince1970 > 0 && $0.value.timeIntervalSince(now) <= 5 }
            .sorted { $0.value > $1.value }.prefix(128).map { ($0.key, $0.value) })
        // Older connected MCP processes may retain the previous result in their JSON.
        // Remember a newer report as a watermark, so clearing it cannot relight that result.
        for (key, report) in supersedingReports {
            guard let event = events[key], report > event,
                  report.timeIntervalSince(now) <= 5 else { continue }
            acknowledged[key] = max(acknowledged[key] ?? .distantPast, report)
        }
    }
    func isUnread(_ key: String) -> Bool {
        guard let event = events[key] else { return false }
        return acknowledged[key].map { $0 < event } ?? true
    }
    mutating func view(_ key: String) {
        guard let event = events[key] else { return }
        acknowledged[key] = max(acknowledged[key] ?? .distantPast, event)
    }
}
