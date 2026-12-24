import Foundation

/// What the collapsed notch shows, and how. Pure so the rules can be tested without the notch UI.
/// The bar stays as small as it can: it grows only when something needs a glance.
enum ClosedStatusPolicy {
    enum AgentKind: Equatable { case needsYou, working, resultReady }

    struct AgentInput: Equatable {
        var id: String
        var needsYou: Bool
        var working: Bool
        var unread: Bool
    }

    struct EventInput: Equatable {
        var id: String
        var title: String
        var startMinutes: Int
        var endMinutes: Int = 0
        var isAllDay: Bool
        var isObservance: Bool
    }

    /// A short-lived detail that explains why an agent changed state.
    struct DetailCue: Equatable {
        var id: String
        var kind: AgentKind
        var text: String
    }

    enum Content: Equatable {
        /// One orb per agent (most urgent first) and a summary of how many are in each state.
        case agents(ids: [String], kind: AgentKind, working: Int, needsYou: Int, ready: Int)
        /// A few seconds of one line of context when an agent needs you or has finished.
        case agentDetail(id: String, kind: AgentKind, text: String)
        /// A meeting in progress, for its whole length. The notch shows how far through it is.
        case live(Live)
        case event(id: String, title: String, minutesAway: Int)
        case shelf(count: Int)
        case none
    }

    struct Live: Equatable {
        enum Phase: Equatable {
            /// The first minutes: the meeting has begun and the notch turns green.
            case starting
            case inSession
            /// The last minutes, when what comes next matters.
            case ending
        }
        var id: String
        var title: String
        var startMinutes: Int
        var endMinutes: Int
        var minutesLeft: Int
        var phase: Phase
        /// The next meeting when it follows straight on, so the end of this one can say what is coming.
        var nextTitle: String?

        var progress: Double {
            let length = max(1, endMinutes - startMinutes)
            return min(1, max(0, Double(length - minutesLeft) / Double(length)))
        }
    }

    static let eventLeadMinutes = 15
    static let startingWindowMinutes = 3
    static let endingWindowMinutes = 5
    /// A meeting starting within this many minutes of another's end counts as back to back.
    static let backToBackMinutes = 10

    static func content(agents: [AgentInput], events: [EventInput], nowMinutes: Int, eventCueEnabled: Bool,
                        detailCue: DetailCue? = nil, shelfCueCount: Int? = nil) -> Content {
        func kind(_ a: AgentInput) -> AgentKind? { a.needsYou ? .needsYou : a.working ? .working : a.unread ? .resultReady : nil }
        func rank(_ k: AgentKind) -> Int { k == .needsYou ? 0 : k == .working ? 1 : 2 }
        let ranked = agents.compactMap { a in kind(a).map { (a, $0) } }.sorted { rank($0.1) < rank($1.1) }

        if let cue = detailCue, agents.contains(where: { $0.id == cue.id }) {
            return .agentDetail(id: cue.id, kind: cue.kind, text: cue.text)
        }
        func agentsContent() -> Content {
            .agents(ids: ranked.map(\.0.id), kind: ranked[0].1,
                    working: ranked.filter { $0.1 == .working }.count,
                    needsYou: ranked.filter { $0.1 == .needsYou }.count,
                    ready: ranked.filter { $0.1 == .resultReady }.count)
        }
        if let first = ranked.first, first.1 == .needsYou { return agentsContent() }
        if let count = shelfCueCount, count > 0 { return .shelf(count: count) }
        if !ranked.isEmpty { return agentsContent() }
        guard eventCueEnabled else { return .none }
        let timed = events.filter { !$0.isAllDay && !$0.isObservance }
        // The most recently started meeting wins when two overlap.
        if let live = timed.filter({ $0.endMinutes > $0.startMinutes && $0.startMinutes <= nowMinutes && nowMinutes < $0.endMinutes })
            .max(by: { $0.startMinutes < $1.startMinutes }) {
            let sinceStart = nowMinutes - live.startMinutes
            let left = live.endMinutes - nowMinutes
            let phase: Live.Phase = sinceStart < startingWindowMinutes ? .starting : left <= endingWindowMinutes ? .ending : .inSession
            let next = timed.filter { $0.id != live.id && $0.startMinutes >= live.endMinutes - 1
                && $0.startMinutes - live.endMinutes <= backToBackMinutes }
                .min { $0.startMinutes < $1.startMinutes }
            return .live(Live(id: live.id, title: live.title, startMinutes: live.startMinutes, endMinutes: live.endMinutes,
                              minutesLeft: left, phase: phase, nextTitle: next?.title))
        }
        if let upcoming = timed.filter({ $0.startMinutes > nowMinutes && $0.startMinutes - nowMinutes <= eventLeadMinutes })
            .min(by: { $0.startMinutes < $1.startMinutes }) {
            return .event(id: upcoming.id, title: upcoming.title, minutesAway: upcoming.startMinutes - nowMinutes)
        }
        return .none
    }

    /// Whether this status takes the collapsed notch from Now Playing. A meeting about to start, one that has just
    /// begun or is ending, an agent that needs you and a shelf cue are worth interrupting the music for. A meeting
    /// in its middle and agents that are only working wait behind it. Focus outranks everything, decided elsewhere.
    static func outranksMusic(_ content: Content) -> Bool {
        switch content {
        case .agents(_, let kind, _, _, _): return kind == .needsYou
        case .agentDetail(_, let kind, _): return kind == .needsYou
        case .live(let live): return live.phase != .inSession
        case .event, .shelf: return true
        case .none: return false
        }
    }

    enum BatteryTone: Equatable { case normal, low, charging, full, lowPower }

    static func batteryTone(level: Float, isCharging: Bool, isPluggedIn: Bool, isLowPowerMode: Bool) -> BatteryTone {
        if isLowPowerMode { return .lowPower }
        if level <= 20 && !isCharging && !isPluggedIn { return .low }
        if isCharging || isPluggedIn { return .charging }
        if level >= 100 { return .full }
        return .normal
    }
}

/// "Focus until my next event": a one-tap duration that ends when the next meeting starts.
enum FocusUntilPolicy {
    struct Suggestion: Equatable {
        var title: String
        var startMinutes: Int
        var minutes: Int
    }

    static let minimumMinutes = 10
    static let maximumMinutes = 240

    static func suggestion(events: [ClosedStatusPolicy.EventInput], nowMinutes: Int) -> Suggestion? {
        let next = events.filter { !$0.isAllDay && !$0.isObservance && $0.startMinutes - nowMinutes >= minimumMinutes }
            .min { $0.startMinutes < $1.startMinutes }
        guard let next else { return nil }
        // Round down so focus ends before the meeting, never into it.
        let minutes = min(maximumMinutes, (next.startMinutes - nowMinutes) / 5 * 5)
        guard minutes >= minimumMinutes else { return nil }
        return Suggestion(title: next.title, startMinutes: next.startMinutes, minutes: minutes)
    }
}
