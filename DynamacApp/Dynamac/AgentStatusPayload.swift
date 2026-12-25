// Pure status decoding/lifecycle policy shared by the app and regression harness.
import Foundation

/// Only explicit conversation context/token labels qualify. Account quotas,
/// battery percentages and generic usage labels are a different measurement.
struct AgentContextReading: Equatable, Sendable {
    var headline: String
    var percentUsed: Int?

    static func parse(_ raw: String) -> Self? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count < 140 else { return nil }
        let lower = text.lowercased()
        guard !["weekly", "billing", "account", "credits", "messages", "quota"].contains(where: lower.contains) else { return nil }
        func groups(_ pattern: String) -> [String]? {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                  let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
            return (1..<match.numberOfRanges).map { i in
                Range(match.range(at: i), in: text).map { String(text[$0]) } ?? ""
            }
        }
        if lower.contains("context"), let g = groups(#"\b(\d{1,3})\s*%"#),
           let percent = Int(g[0]), (0...100).contains(percent) {
            let remaining = lower.contains("remaining") || lower.contains("left")
            return Self(headline: remaining ? "\(percent)% context left" : "\(percent)% context", percentUsed: remaining ? 100 - percent : percent)
        }
        // A measured size with no known limit: shown as is, never turned into a percentage.
        if let g = groups(#"^(\d[\d,]*(?:\.\d+)?)\s*([km]?)\s*tokens?\s+in\s+context$"#), let count = amount(g[0], g[1]), count > 0 {
            return Self(headline: "\(g[0])\(g[1].lowercased()) tokens in context", percentUsed: nil)
        }
        if let g = groups(#"\b(\d[\d,]*(?:\.\d+)?)\s*([km]?)\s*tokens?\s*(?:left|remaining)\b"#), let count = amount(g[0], g[1]), count >= 0 {
            return Self(headline: "\(g[0])\(g[1].lowercased()) tokens left", percentUsed: nil)
        }
        if let g = groups(#"\b(\d[\d,]*(?:\.\d+)?)\s*([km]?)\s*(?:/|of)\s*(\d[\d,]*(?:\.\d+)?)\s*([km]?)\s*tokens?\b"#),
           let used = amount(g[0], g[1]), let total = amount(g[2], g[3]), total > 0, used <= total {
            return Self(headline: "\(g[0])\(g[1].lowercased()) / \(g[2])\(g[3].lowercased()) tokens", percentUsed: Int((used / total * 100).rounded()))
        }
        return nil
    }

    /// Percentage means context used. A labeled remaining value must agree with it.
    static func reported(percentUsed: Int?, label: String?) -> Self? {
        if let percentUsed, !(0...100).contains(percentUsed) { return nil }
        let label = label?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let label, !label.isEmpty {
            guard var reading = parse(label) else { return nil }
            if let derived = reading.percentUsed, let percentUsed, derived != percentUsed { return nil }
            if reading.percentUsed == nil { reading.percentUsed = percentUsed }
            return reading
        }
        guard let percentUsed else { return nil }
        return Self(headline: "\(percentUsed)% context", percentUsed: percentUsed)
    }

    private static func amount(_ digits: String, _ suffix: String) -> Double? {
        guard let value = Double(digits.replacingOccurrences(of: ",", with: "")), value.isFinite else { return nil }
        return value * (suffix.lowercased() == "m" ? 1_000_000 : suffix.lowercased() == "k" ? 1_000 : 1)
    }
}

enum AgentRunState: String, Codable {
    case offline, idle, thinking, needsYou, stale

    var label: String {
        switch self {
        case .offline: return "Off"
        case .idle: return "Ready"
        case .thinking: return "Working"
        case .needsYou: return "Needs you"
        case .stale: return "Status stale"
        }
    }

    var isActivelyWorking: Bool { self == .thinking || self == .needsYou }
}

enum AgentReportedState: String, Decodable {
    case working, idle, needsYou, completed
}

enum AgentStatusFreshness {
    static let displayMaxAge: TimeInterval = 30 * 60
    static let liveMaxAge: TimeInterval = 120

    static func isFresh(_ updatedAt: Date, now: Date = Date()) -> Bool {
        let age = now.timeIntervalSince(updatedAt)
        // A future/invalid timestamp cannot keep an agent working indefinitely.
        return age >= -5 && age <= liveMaxAge
    }
}

enum AgentLifecyclePolicy {
    /// `transcriptLive` is the agent's own session file saying a turn is in progress. It is ground truth for
    /// "working", so it beats a stale or idle report, but never hides a request for the user's attention.
    /// `transcriptFinished` is the same file saying the turn is over.
    static func resolve(
        reportedLive: Bool?, reportedState: AgentReportedState? = nil,
        updatedAt: Date?, activityHint: Bool, transcriptLive: Bool = false, transcriptFinished: Bool = false,
        now: Date = Date()
    ) -> AgentRunState {
        let base = resolveReported(reportedLive: reportedLive, reportedState: reportedState,
                                   updatedAt: updatedAt, activityHint: activityHint, now: now)
        if transcriptLive && base != .needsYou { return .thinking }
        // The agent's own file says the turn ended (an interrupted turn sends no Stop report), so a report that
        // still says working is stale, not live.
        if transcriptFinished && base == .thinking && reportedState != nil { return .idle }
        return base
    }

    private static func resolveReported(
        reportedLive: Bool?, reportedState: AgentReportedState?,
        updatedAt: Date?, activityHint: Bool, now: Date
    ) -> AgentRunState {
        if let updatedAt {
            // A confirmed finish remains idle; only ongoing work needs a heartbeat.
            if reportedState == .completed, updatedAt.timeIntervalSince1970 > 0,
               updatedAt.timeIntervalSince(now) <= 5 { return .idle }
            guard AgentStatusFreshness.isFresh(updatedAt, now: now) else { return .stale }
            switch reportedState {
            case .needsYou: return .needsYou
            case .working: return .thinking
            case .idle, .completed: return .idle
            case nil: return reportedLive == true ? .thinking : .idle
            }
        }
        // Foreground/background presence and remembered text are NOT work or approval signals.
        return activityHint ? .thinking : .idle
    }
}

/// Claude plan limits, as Claude Code's status line reports them. Account scope, never per chat.
struct ClaudeAccountUsage: Equatable, Sendable {
    struct Window: Equatable, Sendable {
        var usedPercent: Double
        var resetsAt: Date?
        var remainingPercent: Double { max(0, min(100, 100 - usedPercent)) }
    }
    var fiveHour: Window?
    var sevenDay: Window?
    var observedAt: Date

    /// A window is shown until its own reset time passes. Without a reset time it ages out after six hours.
    func usable(_ window: Window?, now: Date = Date()) -> Window? {
        guard let window, (-5...(8 * 86_400)).contains(now.timeIntervalSince(observedAt)) else { return nil }
        if let reset = window.resetsAt { return reset > now ? window : nil }
        return now.timeIntervalSince(observedAt) < 6 * 3600 ? window : nil
    }

    func isFresh(now: Date = Date()) -> Bool { usable(fiveHour, now: now) != nil || usable(sevenDay, now: now) != nil }

    /// Older than a quarter hour: show "as of" so a last-known value is never mistaken for live.
    func isAged(now: Date = Date()) -> Bool { now.timeIntervalSince(observedAt) > 900 }
}

/// Claude Code use measured from local files: the current 5-hour block against the user's own busiest block.
/// This is not the plan limit, which only Anthropic knows, and is never labeled as one.
struct ClaudeLocalUsage: Equatable, Sendable {
    var blockEnd: Date?
    var blockTokens: Double
    var peakBlockTokens: Double
    var weekTokens: Double = 0
    var peakWeekTokens: Double = 0
    /// False while the first pass over the history is still running; peaks are not trusted until then.
    var complete = true
    var observedAt: Date

    /// The last seven days against this Mac's own busiest seven days.
    var weekShareOfPeak: Double { peakWeekTokens > 0 ? min(1, weekTokens / peakWeekTokens) : 0 }
    func hasWeek(now: Date = Date()) -> Bool { complete && weekTokens > 0 && peakWeekTokens > 0 && (-5...7200).contains(now.timeIntervalSince(observedAt)) }

    func isCurrent(now: Date = Date()) -> Bool {
        guard let blockEnd, blockTokens > 0 else { return false }
        return blockEnd > now && (-5...7200).contains(now.timeIntervalSince(observedAt))
    }

    /// Share of the user's own busiest recent block, 0...1.
    var shareOfPeak: Double { peakBlockTokens > 0 ? min(1, blockTokens / peakBlockTokens) : 0 }

    func timeLeftText(now: Date = Date()) -> String? {
        guard let blockEnd, blockEnd > now else { return nil }
        let minutes = Int(ceil(blockEnd.timeIntervalSince(now) / 60))
        return minutes >= 60 ? "\(minutes / 60)h \(String(format: "%02d", minutes % 60))m left" : "\(minutes)m left"
    }
}

struct AgentStatusPayload: Decodable {
    var agents: [String: Entry]
    var completions: [String: Entry]?
    var accountUsage: AccountUsageEntry?

    struct AccountUsageEntry: Decodable {
        struct Window: Decodable { var usedPercent: Double; var resetsAt: Double? }
        struct Claude: Decodable { var fiveHour: Window?; var sevenDay: Window?; var observedAt: String }
        var claude: Claude?
        struct Local: Decodable {
            var blockEnd: Double?; var blockTokens: Double?; var peakBlockTokens: Double?
            var weekTokens: Double?; var peakWeekTokens: Double?; var complete: Bool?; var observedAt: String
        }
        var claudeLocal: Local?
    }

    var claudeLocalUsage: ClaudeLocalUsage? {
        guard let local = accountUsage?.claudeLocal, let observed = AgentStatusTimestamp.parse(local.observedAt),
              let tokens = local.blockTokens, tokens.isFinite, tokens >= 0 else { return nil }
        let peak = local.peakBlockTokens.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil } ?? 0
        func clean(_ value: Double?) -> Double { value.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil } ?? 0 }
        return ClaudeLocalUsage(blockEnd: local.blockEnd.flatMap { $0 > 0 ? Date(timeIntervalSince1970: $0) : nil },
                                blockTokens: tokens, peakBlockTokens: peak, weekTokens: clean(local.weekTokens),
                                peakWeekTokens: clean(local.peakWeekTokens), complete: local.complete ?? true, observedAt: observed)
    }

    var claudeAccountUsage: ClaudeAccountUsage? {
        guard let claude = accountUsage?.claude, let observed = AgentStatusTimestamp.parse(claude.observedAt) else { return nil }
        func window(_ w: AccountUsageEntry.Window?) -> ClaudeAccountUsage.Window? {
            guard let w, w.usedPercent.isFinite, (0...100).contains(w.usedPercent) else { return nil }
            return .init(usedPercent: w.usedPercent, resetsAt: w.resetsAt.flatMap { $0 > 0 ? Date(timeIntervalSince1970: $0) : nil })
        }
        return ClaudeAccountUsage(fiveHour: window(claude.fiveHour), sevenDay: window(claude.sevenDay), observedAt: observed)
    }

    static func decode(_ json: String) -> AgentStatusPayload? {
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }

    struct Entry: Decodable {
        var task: String?
        var file: String?
        var workspace: String?
        var live: Bool?
        var state: String?
        var updatedAt: String
        var usagePercent: Int?
        var usageLabel: String?
        var usageSource: String?
        var usageObservedAt: String?
        var contextTokens: Int?
        var usage_percent: Int?
        var usage_label: String?

        var reportedState: AgentReportedState? { state.flatMap(AgentReportedState.init(rawValue:)) }
        var resolvedPercent: Int? {
            guard let value = usagePercent ?? usage_percent, (0...100).contains(value) else { return nil }
            return value
        }
        var resolvedLabel: String? { usageLabel ?? usage_label }
        var usageDate: Date? {
            guard let usageObservedAt else { return nil }
            return AgentStatusTimestamp.parse(usageObservedAt)
        }
        var date: Date {
            AgentStatusTimestamp.parse(updatedAt) ?? .distantPast
        }
    }
}

/// Reuse formatters during polling without changing options or sharing mutable state unsafely.
final class AgentStatusTimestamp: @unchecked Sendable {
    private static let shared = AgentStatusTimestamp()
    private let lock = NSLock()
    private let fractional = ISO8601DateFormatter()
    private let whole = ISO8601DateFormatter()
    private init() {
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        whole.formatOptions = [.withInternetDateTime]
    }
    static func parse(_ value: String) -> Date? {
        shared.lock.lock()
        defer { shared.lock.unlock() }
        return shared.fractional.date(from: value) ?? shared.whole.date(from: value)
    }
}

/// Retain the last good snapshot on a read failure; a valid empty snapshot clears it.
struct AgentStatusCache<Value> {
    private(set) var entries: [String: Value] = [:]

    mutating func replace(ifLoaded loaded: [String: Value]?) {
        if let loaded { entries = loaded }
    }
}

/// A present session owns its context, including an explicitly unknown value.
/// Host-wide window context must never fill a missing session reading.
enum AgentContextSelection {
    static func current<Value>(hostRunning: Bool, sessionReadings: [Value?], helper: () -> Value?) -> Value? {
        guard hostRunning else { return nil }
        if !sessionReadings.isEmpty {
            return sessionReadings.count == 1 ? sessionReadings[0] : nil
        }
        return helper()
    }
}

/// The same deadline and exactly-once completion gate serves every agent read.
@MainActor
final class AgentReplyGate<Value: Sendable> {
    private var continuation: CheckedContinuation<Value, Never>?
    private init(_ continuation: CheckedContinuation<Value, Never>) { self.continuation = continuation }

    @discardableResult
    private func finish(_ value: Value) -> Bool {
        guard let continuation else { return false }
        self.continuation = nil
        continuation.resume(returning: value)
        return true
    }

    static func read(timeout: Duration = .seconds(3), fallback: Value,
                     onTimeout: @escaping @MainActor () -> Void = {},
                     send: (@escaping @Sendable (Value) -> Void) -> Void) async -> Value {
        await withCheckedContinuation { continuation in
            let gate = AgentReplyGate(continuation)
            let deadline = Task { @MainActor in
                try? await Task.sleep(for: timeout)
                guard !Task.isCancelled else { return }
                if gate.finish(fallback) { onTimeout() }
            }
            send { value in
                Task { @MainActor in
                    if gate.finish(value) { deadline.cancel() }
                }
            }
        }
    }
}
