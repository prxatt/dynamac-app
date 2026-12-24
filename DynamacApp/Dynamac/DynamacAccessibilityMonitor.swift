import AppKit
import Foundation

extension Notification.Name {
    static let dynamacAccessibilityTrustDidChange = Notification.Name("DynamacAccessibilityTrustDidChange")
}

/// Agent-window access belongs to the existing non-sandboxed helper, not the main app.
@MainActor
final class DynamacAccessibilityMonitor: ObservableObject {
    static let shared = DynamacAccessibilityMonitor()
    @Published private(set) var isTrusted = false
    @Published private(set) var isAwaitingUserGrant = false
    @Published private(set) var windowStatus: AgentWindowBridgePayload.Status = .unavailable
    private(set) var windowSnapshot = AgentWindowBridgePayload(status: .unavailable)
    private(set) var lastCheckedAt: Date = .distantPast
    private var timer: Timer?
    private var refreshTask: Task<AgentWindowBridgePayload, Never>?
    private var activationObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?

    static var expectedInstallPath: String { DynamacStorage.canonicalInstallPath }
    var isRunningFromExpectedInstall: Bool {
        (Bundle.main.bundlePath as NSString).standardizingPath == Self.expectedInstallPath
    }
    var canRequestAccessibility: Bool { windowStatus == .permissionRequired || isTrusted }
    var accessStatusLabel: String {
        switch windowStatus {
        case .ready: return "Ready"
        case .permissionRequired: return "Access needed"
        case .busy: return "Reading windows…"
        case .timedOut: return "Read timed out"
        case .unavailable: return "Helper unavailable"
        }
    }
    var settingsHint: String {
        switch windowStatus {
        case .ready: return "The Helper can read supported agent windows. LIVE tasks still come from the agent connection."
        case .permissionRequired: return "Enable DynaMac in macOS access settings. If it is already on, remove its old entry and add DynaMac from Applications again."
        case .busy: return "The Helper is finishing a bounded read. LIVE reporting remains available."
        case .timedOut: return "An agent window did not respond in time. Try Check again; LIVE reporting remains available."
        case .unavailable: return "The signed Helper could not be reached. Reopen the installed DynaMac and check again. LIVE reporting remains separate."
        }
    }
    var enablePromptTitle: String { isTrusted ? "Agent windows are ready" : "Connect DynaMac" }

    private init() {
        start()
        activationObserver = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in _ = await self?.refreshWindows(force: true) }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in _ = await self?.refreshWindows(force: true) }
        }
    }
    deinit {
        timer?.invalidate()
        if let activationObserver { NotificationCenter.default.removeObserver(activationObserver) }
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
    }

    func start() {
        guard timer == nil else { return }
        let t = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in _ = await self?.refreshWindows() }
        }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        timer = t
        _ = refresh(reason: "start")
    }
    func stop() { timer?.invalidate(); timer = nil }

    @discardableResult
    func refresh(reason: String = "") -> Bool {
        Task { @MainActor in _ = await refreshWindows() }
        return isTrusted
    }
    func refreshAfterReturningFromSettings() { recheckNow() }
    func recheckNow() { Task { @MainActor in _ = await refreshWindows(force: true) } }

    func refreshWindows(force: Bool = false) async -> AgentWindowBridgePayload {
        if let refreshTask { return await refreshTask.value }
        if !force, Date().timeIntervalSince(lastCheckedAt) < 4 { return windowSnapshot }
        let task = Task { @MainActor in await XPCHelperClient.shared.readAgentWindows() }
        refreshTask = task
        let value = await task.value
        refreshTask = nil
        lastCheckedAt = Date()
        windowSnapshot = value
        if windowStatus != value.status { windowStatus = value.status }
        let trusted = value.status.accessibilityTrust(previous: isTrusted)
        if trusted { isAwaitingUserGrant = false }
        if trusted != isTrusted {
            isTrusted = trusted
            NotificationCenter.default.post(name: .dynamacAccessibilityTrustDidChange, object: nil, userInfo: ["trusted": trusted])
        }
        return value
    }

    /// Only an explicit user action can request the Helper's OS permission.
    func requestAccess(force: Bool = true) {
        guard windowStatus == .permissionRequired else { return }
        isAwaitingUserGrant = true
        XPCHelperClient.shared.requestAccessibilityAuthorization()
        _ = openSettings()
    }
    @discardableResult func openSettings() -> Bool {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return false }
        return NSWorkspace.shared.open(url)
    }
}
