//
//  AgentsStatusBoard.swift
//  Dynamac — agent presence with real work labels (files / tasks, not "In focus" twice).
//

import AppKit
import Foundation
import os
import Defaults

enum AgentTool: String, CaseIterable, Identifiable, Codable, Sendable {
    case claude = "Claude"
    case cursor = "Cursor"
    case codex = "Codex"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .claude: return "sparkles"
        case .cursor: return "cursorarrow.rays"
        case .codex: return "terminal"
        }
    }

    var accentColor: (r: Double, g: Double, b: Double) {
        switch self {
        case .cursor: return (0.20, 0.80, 0.45)
        case .claude: return (0.96, 0.52, 0.18)
        case .codex: return (0.05, 0.30, 0.98)
        }
    }

    var bundleIdentifiers: [String] {
        switch self {
        case .claude:
            return [
                "com.anthropic.claudefordesktop",
                "com.anthropic.claude",
                "com.anthropic.Claude",
                "com.anthropic.claude-code",
                "com.anthropic.claudecode",
            ]
        case .cursor:
            return [
                "com.todesktop.230313mzl4w4u92",
                "com.cursor.Cursor",
                "com.cursor.cursor",
                "com.cursor.ide",
            ]
        case .codex:
            return [
                "com.openai.codex",
                "com.openai.Codex",
                "com.openai.chatgpt.codex",
                "com.openai.chat",
                "com.openai.ChatGPT",
            ]
        }
    }

    func matches(app: NSRunningApplication) -> Bool {
        guard !app.isTerminated, isAgentHostProcess(app) else { return false }

        if let bid = app.bundleIdentifier, bundleIdentifiers.contains(bid) {
            return true
        }

        let name = (app.localizedName ?? "").lowercased()
        switch self {
        case .cursor:
            return name == "cursor"
        case .claude:
            return name == "claude" || name.hasPrefix("claude ")
        case .codex:
            return name == "codex" || name == "openai codex" || name == "chatgpt"
        }
    }

    /// Ignore Dock extras and other non-app processes that borrow another app's name.
    private func isAgentHostProcess(_ app: NSRunningApplication) -> Bool {
        guard app.activationPolicy == .regular else { return false }
        let bid = (app.bundleIdentifier ?? "").lowercased()
        let name = (app.localizedName ?? "").lowercased()
        if bid.hasPrefix("com.apple.dock.external") { return false }
        if name.hasPrefix("dock extra") { return false }
        return true
    }
}

struct AgentStatusSnapshot: Identifiable, Equatable {
    var id: String {
        if let sessionStorageKey { return sessionStorageKey }
        if let sessionLabel, !sessionLabel.isEmpty { return "\(tool.rawValue)::ctx::\(sessionLabel)" }
        return tool.rawValue
    }
    let tool: AgentTool
    var sessionStorageKey: String?
    var sessionLabel: String?
    var state: AgentRunState
    /// Short state chip: Working / Composer / Ready…
    var statusChip: String?
    /// What they're on — file, task, project. Never "In focus".
    var workDescription: String?
    /// Best-effort raw window title for hover preview.
    var windowTitle: String?

    /// Backward-compatible for older UI.
    var detail: String? {
        if let workDescription, !workDescription.isEmpty { return workDescription }
        return statusChip
    }

    /// Longest useful label for hover preview cards.
    var previewText: String {
        if let workDescription, !workDescription.isEmpty { return workDescription }
        if let windowTitle, !windowTitle.isEmpty { return windowTitle }
        if let statusChip, !statusChip.isEmpty { return statusChip }
        return state.label
    }

    func displayWorkLine(accessibilityTrusted: Bool) -> String {
        if let w = workDescription, !w.isEmpty, !AgentsStatusBoard.isGenericStatusLabel(w) {
            return w
        }
        if let title = windowTitle, !title.isEmpty {
            let cleaned = AgentWindowActivity.cleanDisplayTitle(title, tool: tool)
            if !cleaned.isEmpty, !AgentsStatusBoard.isGenericStatusLabel(cleaned) {
                return cleaned
            }
        }
        // Never keep nagging "Enable Accessibility" once we already have a useful line
        // or when the user only needs LIVE MCP (window titles are optional).
        if !accessibilityTrusted {
            if state == .idle { return "" }
            // Soft hint — not a permanent blocker copy.
            return "Waiting for window title…"
        }
        switch state {
        case .offline: return "Not running"
        case .stale: return "Status unavailable — last report expired"
        case .needsYou: return statusChip ?? "Needs you"
        case .thinking:
            if let chip = statusChip, !AgentsStatusBoard.isGenericStatusLabel(chip) { return chip }
            if let title = windowTitle, !title.isEmpty {
                let cleaned = AgentWindowActivity.cleanDisplayTitle(title, tool: tool)
                if !cleaned.isEmpty { return cleaned }
            }
            return "No window title yet"
        case .idle:
            if let w = workDescription, !w.isEmpty, !AgentsStatusBoard.isGenericStatusLabel(w) { return w }
            return ""
        }
    }
}

struct AgentActivityNote: Identifiable, Equatable {
    let id: UUID
    let tool: AgentTool
    let summary: String
    let completedAt: Date?
    let isLive: Bool

    init(
        id: UUID = UUID(),
        tool: AgentTool,
        summary: String,
        completedAt: Date? = nil,
        isLive: Bool
    ) {
        self.id = id
        self.tool = tool
        self.summary = summary
        self.completedAt = completedAt
        self.isLive = isLive
    }
}

@MainActor
final class AgentsStatusBoard: ObservableObject {
    static let shared = AgentsStatusBoard()

    @Published private(set) var completionRevision = 0
    private var completionLedger = AgentCompletionLedger(acknowledged: UserDefaults.standard.dictionary(forKey: "agentViewedCompletions") as? [String: Date] ?? [:])

    @Published private(set) var snapshots: [AgentStatusSnapshot] = []

    @Published private(set) var needsYouToolName: String?
    /// Single headline for closed strip / hero — *work only*, no tool name prefix when redundant.
    @Published private(set) var liveWorkSummary: String = ""
    @Published private(set) var recentCompletion: AgentActivityNote?

    @Published private(set) var accessibilityTrusted: Bool = false
    /// Cached usage for Claude/Codex (MCP first, then AX) — refreshed while apps are connected.
    @Published private(set) var usageByTool: [AgentTool: AgentTokenUsage] = [:]

    private var runningApps: [AgentTool: NSRunningApplication] = [:]
    /// What each agent's own session file says about a turn in progress. The strongest signal that it is working.
    private var transcriptReadings: [AgentTool: [AgentTranscriptActivity.Reading]] = [:]
    private var refreshInFlight = false
    private var trustObserver: NSObjectProtocol?
    private var timer: Timer?
    private var workspaceObserver: NSObjectProtocol?
    private var terminationObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var lastPublishedSignature = ""
    private var lastSummary = ""
    private var lastPublishAt: Date = .distantPast

    private let minPublishInterval: TimeInterval = 20
    private let recentCompletionTTL: TimeInterval = 30 * 60

    init() {
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh(force: true) }
        }
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            Task { @MainActor in self?.noteActivation(app) }
        }

        terminationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let running = NSWorkspace.shared.runningApplications
                self.snapshots.removeAll { snap in !running.contains { snap.tool.matches(app: $0) } }
                self.usageByTool = self.usageByTool.filter { tool, _ in running.contains { tool.matches(app: $0) } }
                self.runningApps = self.runningApps.filter { tool, _ in running.contains { tool.matches(app: $0) } }
                self.needsYouToolName = self.snapshots.first(where: { $0.state == .needsYou })?.tool.rawValue
                self.liveWorkSummary = self.buildHeadline(from: self.snapshots)
                if self.snapshots.isEmpty { self.recentCompletion = nil }
                self.refresh(force: true)
            }
        }

        trustObserver = NotificationCenter.default.addObserver(
            forName: .dynamacAccessibilityTrustDidChange,
            object: nil,
            queue: .main
        ) { [weak self] note in
            Task { @MainActor in
                if let trusted = note.userInfo?["trusted"] as? Bool {
                    self?.accessibilityTrusted = trusted
                } else {
                    self?.syncAccessibilityTrust()
                }
                self?.refresh(force: true)
            }
        }

        _ = DynamacAccessibilityMonitor.shared
        syncAccessibilityTrust()
    }

    deinit {
        if let workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
        }
        if let trustObserver {
            NotificationCenter.default.removeObserver(trustObserver)
        }
        if let terminationObserver { NSWorkspace.shared.notificationCenter.removeObserver(terminationObserver) }
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
    }

    func startPolling(interval: TimeInterval = 2.5) {
        stopPolling()
        refresh()
        let t = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        t.tolerance = interval * 0.25
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stopPolling() {
        timer?.invalidate()
        timer = nil
    }

    private func noteActivation(_ app: NSRunningApplication) {
        if let tool = AgentTool.allCases.first(where: { $0.matches(app: app) }) {
            viewCompletions(for: tool)
        }
        refresh()
    }

    func refresh(force: Bool = false) {
        let now = Date()
        if !force, now.timeIntervalSince(lastAgentRefreshAt) < minAgentRefreshInterval {
            syncAccessibilityTrust()
            return
        }
        guard !refreshInFlight else { return }
        refreshInFlight = true
        lastAgentRefreshAt = now
        syncAccessibilityTrust()

        Task { @MainActor in
            defer { self.refreshInFlight = false }
            await AgentStatusBridge.refreshCache()
            let previous = self.completionLedger.events
            let viewed = self.completionLedger.acknowledged
            self.completionLedger.replace(AgentStatusBridge.completionEvents, supersedingReports: AgentStatusBridge.sessionUpdates)
            if viewed != self.completionLedger.acknowledged {
                UserDefaults.standard.set(self.completionLedger.acknowledged, forKey: "agentViewedCompletions")
            }
            if previous != self.completionLedger.events || viewed != self.completionLedger.acknowledged {
                self.completionRevision &+= 1
            }
            let running = NSWorkspace.shared.runningApplications
            let tools = AgentTool.allCases.filter { tool in running.contains { tool.matches(app: $0) } }
            self.transcriptReadings = await Self.readTranscripts(for: tools)
            _ = await DynamacAccessibilityMonitor.shared.refreshWindows()
            syncAccessibilityTrust()
            await self.applyRefresh(front: NSWorkspace.shared.frontmostApplication)
        }
    }

    /// The app is sandboxed and cannot see the agents' session folders, so its helper reads them.
    private static func readTranscripts(for tools: [AgentTool]) async -> [AgentTool: [AgentTranscriptActivity.Reading]] {
        func kind(_ tool: AgentTool) -> AgentTranscriptActivity.Kind { tool == .claude ? .claude : tool == .codex ? .codex : .cursor }
        let kinds = tools.map(kind)
        guard !kinds.isEmpty else { return [:] }
        let readings = await XPCHelperClient.shared.readAgentTranscripts(kinds) ?? [:]
        return Dictionary(uniqueKeysWithValues: tools.compactMap { tool in readings[kind(tool)].map { (tool, $0) } })
    }

    private func applyRefresh(front: NSRunningApplication?) async {
        let running = NSWorkspace.shared.runningApplications

        var hints: [AgentTool: AgentWindowActivity.Hint] = [:]
        var windowContexts: [AgentTool: [String]] = [:]
        let payload = DynamacAccessibilityMonitor.shared.windowSnapshot
        let hosts = payload.status == .ready && Date().timeIntervalSince(payload.observedAt) <= 10 ? payload.hosts.filter { host in
            running.contains { $0.processIdentifier == host.pid && $0.bundleIdentifier == host.bundleIdentifier }
        } : []
        for tool in AgentTool.allCases {
            hints[tool] = AgentWindowActivity.hint(for: tool, hosts: hosts)
            windowContexts[tool] = AgentWindowActivity.distinctContextLabels(for: tool, hosts: hosts)
        }

        let next = buildSnapshots(
            running: running,
            hints: hints,
            windowContexts: windowContexts,
            front: front
        )

        if !next.filter(\.state.isActivelyWorking).isEmpty {
            recentCompletion = nil
        }

        let summary = next.map { "\($0.tool.rawValue)=\($0.state.label)" }.joined(separator: ",")
            + " live=" + transcriptReadings.map { "\($0.key.rawValue):\($0.value.filter(\.isLive).count)/\($0.value.count)" }.joined(separator: ",")
            + " ax=\(accessibilityTrusted) display=\(displayAgents.count)"
        if summary != lastSummary {
            lastSummary = summary
            Logger(subsystem: "com.dynamac.app", category: "agents").debug("agents \(summary, privacy: .public)")
        }
        if next != snapshots {
            snapshots = next
            let need = next.first(where: { $0.state == .needsYou })?.tool.rawValue
            if need != needsYouToolName {
                needsYouToolName = need
            }
        }

        let line = buildHeadline(from: next)
        if liveWorkSummary != line {
            liveWorkSummary = line
        }

        pruneStaleCompletion()
        if next.isEmpty {
            liveWorkSummary = ""
            recentCompletion = nil
        }

        refreshUsageCaches(force: false)
    }

    private func refreshUsageCaches(force: Bool) {
        var next: [AgentTool: AgentTokenUsage] = [:]
        for tool in AgentTool.allCases {
            next[tool] = tokenUsage(for: tool)
        }
        if next != usageByTool { usageByTool = next }
    }

    /// Context changes only when a request completes, so the last good reading stays visible for fifteen
    /// minutes instead of blinking to "not reported" between updates. It is per chat, never shared.
    private var heldUsage: [String: (usage: AgentTokenUsage, at: Date)] = [:]

    private func held(_ key: String, current: AgentTokenUsage?) -> AgentTokenUsage? {
        let now = Date()
        if let current { heldUsage[key] = (current, now); return current }
        if let last = heldUsage[key], now.timeIntervalSince(last.at) < 900 { return last.usage }
        return nil
    }

    func usage(for snap: AgentStatusSnapshot) -> AgentTokenUsage? {
        guard NSWorkspace.shared.runningApplications.contains(where: { snap.tool.matches(app: $0) }) else { return nil }
        if let key = snap.sessionStorageKey {
            let current = AgentStatusBridge.session(forStorageKey: key).flatMap { AgentTokenUsageReader.usageFromMCP(session: $0) }
            return held(key, current: current)
        }
        return held(snap.tool.rawValue, current: tokenUsage(for: snap.tool))
    }

    func cachedOrFreshUsage(for tool: AgentTool) -> AgentTokenUsage? {
        tokenUsage(for: tool)
    }

    func usageChip(for tool: AgentTool) -> String? {
        guard let usage = tokenUsage(for: tool), usage.isUsable else { return nil }
        return usage.headline
    }

    private func buildSnapshots(
        running: [NSRunningApplication],
        hints: [AgentTool: AgentWindowActivity.Hint],
        windowContexts: [AgentTool: [String]],
        front: NSRunningApplication?
    ) -> [AgentStatusSnapshot] {
        var next: [AgentStatusSnapshot] = []

        for tool in AgentTool.allCases {
            let found = running.filter { tool.matches(app: $0) }
            guard !found.isEmpty else {
                runningApps[tool] = nil
                continue
            }
            runningApps[tool] = found.first
            let hint = hints[tool] ?? AgentWindowActivity.Hint(isLive: false, workTitle: nil, statusChip: nil, rawTitle: nil)
            let sessions = AgentStatusBridge.recentSessions(for: tool)
            let contexts = windowContexts[tool] ?? []

            if sessions.isEmpty {
                if Defaults[.agentPreviewAllTabs], !contexts.isEmpty {
                    for label in contexts {
                        next.append(
                            makeSnapshot(
                                tool: tool,
                                session: nil,
                                contextLabel: label,
                                apps: found,
                                hint: hint,
                                front: front
                            )
                        )
                    }
                } else {
                    next.append(
                        makeSnapshot(
                            tool: tool,
                            session: nil,
                            contextLabel: contexts.first,
                            apps: found,
                            hint: hint,
                            front: front
                        )
                    )
                }
            } else {
                for session in sessions {
                    next.append(
                        makeSnapshot(
                            tool: tool,
                            session: session,
                            contextLabel: session.sessionLabel,
                            apps: found,
                            hint: hint,
                            front: front
                        )
                    )
                }
            }
        }

        return next
    }

    private func makeSnapshot(
        tool: AgentTool,
        session: AgentReportedStatus?,
        contextLabel: String?,
        apps: [NSRunningApplication],
        hint: AgentWindowActivity.Hint,
        front: NSRunningApplication?
    ) -> AgentStatusSnapshot {
        let rawTitle = hint.rawTitle

        var work: String? = {
            if let session, !session.taskLine.isEmpty { return session.taskLine }
            return nil
        }()

        if session == nil, work == nil { work = contextLabel ?? hint.workTitle ?? transcriptReadings[tool]?.first(where: \.isLive)?.project }

        if let current = work, !current.isEmpty {
            work = Self.stripFilePrefix(from: current)
        }

        // Per-session reports take precedence over tool-wide inferred activity. A session's own file speaks only
        // for that session: another chat running must never make this one look busy.
        let readings = transcriptReadings[tool] ?? []
        let transcript: (live: Bool, finished: Bool) = {
            guard let session else { return (readings.contains(where: \.isLive), false) }
            guard let match = readings.first(where: { !$0.sessionID.isEmpty && session.storageKey.localizedCaseInsensitiveContains($0.sessionID) }) else { return (false, false) }
            return (match.isLive, !match.isLive)
        }()
        let activityHint = hint.isLive
        let state = AgentLifecyclePolicy.resolve(
            reportedLive: session?.isLive,
            reportedState: session?.reportedState,
            updatedAt: session?.updatedAt,
            activityHint: activityHint,
            transcriptLive: transcript.live,
            transcriptFinished: transcript.finished
        )

        let displayLabel = session?.sessionLabel ?? contextLabel

        return AgentStatusSnapshot(
            tool: tool,
            sessionStorageKey: session?.storageKey,
            sessionLabel: displayLabel,
            state: state,
            statusChip: state == .thinking ? (session == nil ? "Activity detected" : "Working") : state.label,
            workDescription: work,
            windowTitle: session == nil ? rawTitle : nil
        )
    }

    /// Headline is *what is being worked on* — never "Cursor · Cursor · In focus".
    private func buildHeadline(from next: [AgentStatusSnapshot]) -> String {
        let active = next.filter(\.state.isActivelyWorking)
        let pool = active.isEmpty ? next.filter { $0.state != .offline } : active
        guard !pool.isEmpty else { return "" }

        // Prefer concrete work labels.
        let withWork = pool.compactMap { snap -> String? in
            guard let w = snap.workDescription, !w.isEmpty, !Self.isGenericStatusLabel(w) else { return nil }
            if pool.count == 1 { return w }
            return "\(snap.tool.rawValue) · \(w)"
        }
        if let first = withWork.first {
            if withWork.count == 1 {
                return DynamacTextSanitize.truncateAtWordBoundary(first, maxChars: 56, ellipsis: true)
            }
            return DynamacTextSanitize.truncateAtWordBoundary(
                withWork.prefix(2).joined(separator: "  ·  "),
                maxChars: 64,
                ellipsis: true
            )
        }

        // No concrete work — closed/open strips stay quiet (no "Active" spam).
        return ""
    }

    // Completion is reserved for a future explicitly reported result event.

    private func pruneStaleCompletion() {
        guard let recent = recentCompletion, let at = recent.completedAt else { return }
        if Date().timeIntervalSince(at) > recentCompletionTTL {
            recentCompletion = nil
        }
    }

    var shouldShowOnNowPlaying: Bool { true }

    /// Fixed tool order — never shuffle on click.
    private static let displayOrder: [AgentTool] = [.cursor, .claude, .codex]

    /// What the orbs show: one per app, unless several chats of that app are busy at once, then one per busy chat.
    /// A quiet app with five old chats is still one orb. The panel lists every chat.
    var orbAgents: [AgentStatusSnapshot] {
        let rows = displayAgents
        var seen: [AgentTool] = []
        for row in rows where !seen.contains(row.tool) { seen.append(row.tool) }
        return seen.flatMap { tool -> [AgentStatusSnapshot] in
            let mine = rows.filter { $0.tool == tool }
            let busy = mine.filter { $0.state == .thinking || $0.state == .needsYou }
            if busy.count >= 2 { return busy }
            let best = mine.first { $0.state == .needsYou } ?? mine.first { $0.state == .thinking }
                ?? mine.first { hasUnviewedCompletion(for: $0) } ?? mine.first
            return best.map { [$0] } ?? []
        }
    }

    var displayAgents: [AgentStatusSnapshot] {
        snapshots
            .filter { snap in snap.state != .offline && NSWorkspace.shared.runningApplications.contains { snap.tool.matches(app: $0) } }
            .filter { $0.tool.isPreviewEnabled }
            .sorted { lhs, rhs in
                let left = Self.displayOrder.firstIndex(of: lhs.tool) ?? 99
                let right = Self.displayOrder.firstIndex(of: rhs.tool) ?? 99
                if left != right { return left < right }
                return (lhs.sessionLabel ?? "") < (rhs.sessionLabel ?? "")
            }
    }

    var visibleAgents: [AgentStatusSnapshot] {
        snapshots.filter { $0.state != .offline }
    }

    private func syncAccessibilityTrust() {
        let trusted = DynamacAccessibilityMonitor.shared.isTrusted
        if trusted != accessibilityTrusted {
            accessibilityTrusted = trusted
        }
    }

    private var lastAgentRefreshAt: Date = .distantPast
    private let minAgentRefreshInterval: TimeInterval = 1.5

    var runningAgents: [AgentStatusSnapshot] {
        snapshots.filter(\.state.isActivelyWorking)
    }

    var idleAgents: [AgentStatusSnapshot] {
        snapshots.filter { $0.state == .idle }
    }

    /// For closed-notch / compact strips — work first.
    var liveScrollSummary: String {
        guard !runningAgents.isEmpty else {
            if let recent = recentCompletion { return recent.summary }
            return ""
        }
        if !liveWorkSummary.isEmpty { return liveWorkSummary }
        return ""
    }

    /// Best work string for a row — MCP task already on the snapshot when present.
    func liveWorkLine(for snap: AgentStatusSnapshot) -> String? {
        if let w = snap.workDescription, !w.isEmpty, !Self.isGenericStatusLabel(w) {
            let stripped = Self.stripFilePrefix(from: w)
            if !Self.looksLikeFileOnly(stripped) { return stripped }
        }
        if let key = snap.sessionStorageKey,
           let reported = AgentStatusBridge.session(forStorageKey: key),
           !reported.taskLine.isEmpty {
            return Self.stripFilePrefix(from: reported.taskLine)
        }
        return nil
    }

    private static func stripFilePrefix(from text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for sep in [" — ", " – ", " - "] {
            guard let range = trimmed.range(of: sep) else { continue }
            let left = String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            let right = String(trimmed[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            if looksLikeFileOnly(left), !right.isEmpty { return right }
        }
        return trimmed
    }

    private static func looksLikeFileOnly(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let ext = (trimmed as NSString).pathExtension.lowercased()
        let known: Set<String> = [
            "swift", "ts", "tsx", "js", "jsx", "py", "md", "json", "html", "css",
            "go", "rs", "c", "cpp", "h", "m", "mm", "rb", "java", "kt", "txt",
            "yml", "yaml", "toml", "sh", "vue", "svelte",
        ]
        return known.contains(ext) && !trimmed.contains(" ")
    }

    private static func looksLikePromptLeak(_ text: String) -> Bool {
        let lower = text.lowercased()
        let markers = [
            "task:", "status data", "rewrite", "macos strip", "<data",
            "you are only", "whole words only", "status line:",
            "in focus",
        ]
        return markers.contains { lower.contains($0) }
    }

    /// Status-only labels that must not appear as work previews or closed-notch tickers.
    nonisolated static func isGenericStatusLabel(_ text: String) -> Bool {
        let lower = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let generic: Set<String> = [
            "active", "editing", "working", "open", "ready", "off",
            "thinking", "composer", "agent", "running", "in focus",
            "reading window title…", "reading window title...",
            "waiting for window title…", "waiting for window title...",
            "cursor focused", "claude focused", "codex focused",
        ]
        return generic.contains(lower)
    }

    func bringToFront(_ tool: AgentTool) {
        guard let app = runningApps[tool]
            ?? NSWorkspace.shared.runningApplications.first(where: { tool.matches(app: $0) })
        else { return }
        AgentAXContext.activate(app)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.35))
            refresh(force: true)
        }
    }

    func tokenUsage(for tool: AgentTool) -> AgentTokenUsage? {
        let running = NSWorkspace.shared.runningApplications
        let sessions = AgentStatusBridge.recentSessions(for: tool)
        return AgentContextSelection.current(
            hostRunning: running.contains { tool.matches(app: $0) },
            sessionReadings: sessions.map { AgentTokenUsageReader.usageFromMCP(session: $0) }
        ) {
            var payload = DynamacAccessibilityMonitor.shared.windowSnapshot
            payload.hosts = payload.hosts.filter { host in
                running.contains { !$0.isTerminated && $0.processIdentifier == host.pid && $0.bundleIdentifier == host.bundleIdentifier }
            }
            return AgentTokenUsageReader.readHelper(for: tool, snapshot: payload)
        }
    }

    func hasUnviewedCompletion(for tool: AgentTool) -> Bool {
        completionLedger.events.keys.contains { ($0 == tool.rawValue || $0.hasPrefix(tool.rawValue + "::")) && completionLedger.isUnread($0) }
    }

    func viewCompletion(for snap: AgentStatusSnapshot) {
        let previous = completionLedger.acknowledged
        completionLedger.view(snap.sessionStorageKey ?? snap.id)
        // Old, completed sessions may no longer have a recent context row.
        if snap.sessionStorageKey == nil { viewCompletions(for: snap.tool); return }
        guard previous != completionLedger.acknowledged else { return }
        UserDefaults.standard.set(completionLedger.acknowledged, forKey: "agentViewedCompletions")
        completionRevision &+= 1
    }

    private func viewCompletions(for tool: AgentTool) {
        let previous = completionLedger.acknowledged
        for key in completionLedger.events.keys where key == tool.rawValue || key.hasPrefix(tool.rawValue + "::") {
            completionLedger.view(key)
        }
        guard previous != completionLedger.acknowledged else { return }
        UserDefaults.standard.set(completionLedger.acknowledged, forKey: "agentViewedCompletions")
        completionRevision &+= 1
    }

    func hasUnviewedCompletion(for snap: AgentStatusSnapshot) -> Bool {
        completionLedger.isUnread(snap.sessionStorageKey ?? snap.id)
    }

    /// Visual orb state — dim idle, animated thinking/live when MCP or board says active.
    func orbState(for snap: AgentStatusSnapshot) -> LiquidOrbState {
        if snap.state == .stale { return .idle }
        if snap.state == .needsYou { return .live }

        let session = snap.sessionStorageKey.flatMap { AgentStatusBridge.session(forStorageKey: $0) }
        let mcpPulsing = session.map { AgentStatusBridge.isSessionPulsing($0) } ?? false
        let mcpLive = session.map { AgentStatusBridge.isSessionLive($0) } ?? false

        if snap.state.isActivelyWorking {
            return mcpPulsing ? .live : .thinking
        }
        if mcpPulsing { return .live }
        if mcpLive { return .thinking }
        return .idle
    }

    func livePreview(for tool: AgentTool) -> AgentAXSnapshot? {
        guard accessibilityTrusted else { return nil }
        guard let snap = snapshots.first(where: { $0.tool == tool }), snap.state != .offline else { return nil }
        let title = snap.windowTitle ?? ""
        let doc = snap.workDescription ?? ""
        guard !title.isEmpty || !doc.isEmpty else { return nil }
        return AgentAXSnapshot(
            windowTitle: title,
            documentHint: doc,
            accessibilityTrusted: true
        )
    }

    func requestAccessibility() {
        DynamacAccessibilityMonitor.shared.requestAccess(force: true)
    }
}
