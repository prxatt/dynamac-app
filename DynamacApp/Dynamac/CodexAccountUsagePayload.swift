import Foundation
import CoreFoundation

/// Sanitized account measurements. Context tokens are a separate, per-thread source.
struct CodexAccountUsagePayload: Codable, Equatable, Sendable {
    enum Status: String, Codable, Sendable { case loading, ready, unavailable, signInRequired }
    struct Window: Codable, Equatable, Sendable {
        var usedPercent: Double
        var durationMinutes: Int
        var resetsAt: Date?
        var remainingPercent: Double { max(0, 100 - usedPercent) }
    }
    var status: Status
    var observedAt: Date = .distantPast
    var fiveHour: Window?
    var weekly: Window?
    var creditBalance: String?
    var unlimitedCredits = false
    var availableResets: Int?
    var resetExpiries: [Date] = []

    func isFresh(now: Date = Date()) -> Bool {
        status == .ready && (-2...45).contains(now.timeIntervalSince(observedAt))
    }
    /// Allowances change slowly, so the meters stay on screen for ten minutes after the last good reading.
    /// Warnings still need the stricter `isFresh`.
    func isDisplayable(now: Date = Date()) -> Bool {
        status == .ready && (-2...600).contains(now.timeIntervalSince(observedAt))
    }
    /// A stale or reset-pending measurement cannot light an allowance warning.
    func fiveHourRemainingFraction(now: Date = Date()) -> Double? {
        guard isFresh(now: now), let fiveHour,
              fiveHour.resetsAt.map({ $0 > now }) ?? true else { return nil }
        return fiveHour.remainingPercent / 100
    }
    func hasReachedLimit(now: Date = Date()) -> Bool {
        guard isFresh(now: now) else { return false }
        return [fiveHour, weekly].compactMap { $0 }.contains {
            $0.usedPercent >= 100 && ($0.resetsAt.map { $0 > now } ?? true)
        }
    }
    var json: String {
        guard let data = try? JSONEncoder().encode(self) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
    static func decode(_ json: String) -> Self? {
        guard json.utf8.count <= 16_384, let data = json.data(using: .utf8),
              let value = try? JSONDecoder().decode(Self.self, from: data),
              value.resetExpiries.count <= 64 else { return nil }
        for window in [value.fiveHour, value.weekly].compactMap({ $0 }) {
            guard window.usedPercent.isFinite, (0...100).contains(window.usedPercent) else { return nil }
        }
        guard value.fiveHour == nil || value.fiveHour?.durationMinutes == 300,
              value.weekly == nil || value.weekly?.durationMinutes == 10_080,
              value.availableResets == nil || (0...100_000).contains(value.availableResets!) else { return nil }
        return value
    }

    static func fromAPI(_ result: [String: Any], now: Date = Date()) -> Self {
        let bucket: [String: Any]?
        if let buckets = result["rateLimitsByLimitId"] as? [String: Any] {
            // Never substitute a model-specific bucket for the shared Codex allowance.
            bucket = buckets["codex"] as? [String: Any]
        } else {
            let legacy = result["rateLimits"] as? [String: Any]
            bucket = legacy?["limitId"] as? String == "codex" || legacy?["limitId"] == nil ? legacy : nil
        }
        guard let bucket else { return Self(status: .unavailable) }
        var value = Self(status: .ready, observedAt: now)
        for raw in [bucket["primary"], bucket["secondary"]] {
            guard let row = raw as? [String: Any], let used = number(row["usedPercent"]),
                  (0...100).contains(used), let duration = integer(row["windowDurationMins"]),
                  [300, 10_080].contains(duration) else { continue }
            let reset = number(row["resetsAt"]).flatMap { $0 > 0 ? Date(timeIntervalSince1970: $0) : nil }
            let window = Window(usedPercent: used, durationMinutes: duration, resetsAt: reset)
            if duration == 300 { value.fiveHour = window } else { value.weekly = window }
        }
        if let credits = bucket["credits"] as? [String: Any] {
            value.unlimitedCredits = credits["unlimited"] as? Bool == true
            if let raw = credits["balance"] as? String, raw.count <= 40,
               let amount = Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")), amount >= 0,
               !amount.isNaN, raw.range(of: #"^\d+(?:\.\d+)?$"#, options: .regularExpression) != nil {
                value.creditBalance = NSDecimalNumber(decimal: amount).stringValue
            }
        }
        if let resets = result["rateLimitResetCredits"] as? [String: Any],
           let count = integer(resets["availableCount"]), (0...100_000).contains(count) {
            value.availableResets = count // The service can cap detail rows; never count that array.
            if let rows = resets["credits"] as? [[String: Any]], rows.count <= 64, count > 0 {
                value.resetExpiries = rows.compactMap { row in
                    guard row["status"] as? String == "available", let seconds = number(row["expiresAt"]),
                          seconds > now.timeIntervalSince1970 else { return nil }
                    return Date(timeIntervalSince1970: seconds)
                }.sorted()
            }
        }
        return value
    }

    private static func number(_ value: Any?) -> Double? {
        guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite else { return nil }
        return n.doubleValue
    }
    private static func integer(_ value: Any?) -> Int? {
        guard let n = number(value), n.rounded() == n, n >= 0, n <= Double(Int32.max) else { return nil }
        return Int(n)
    }
}
