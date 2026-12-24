//
//  DynamacViewCoordinator.swift
//  Dynamac — app-wide notch UI state: current tab, HUDs, preferred screen.
//

import AppKit
import Combine
import Defaults
import SwiftUI

@MainActor
final class DynamacViewCoordinator: ObservableObject {
    static let shared = DynamacViewCoordinator()

    @Published var currentView: NotchViews = .home
    /// Explicit orb selection only; never populated by hover or usage refreshes.
    @Published var agentContextSelection: String?
    @Published var helloAnimationRunning = false
    @Published var selectedScreenUUID: String = NSScreen.main?.displayUUID ?? ""
    @Published var optionKeyPressed = false
    @Published var sneakPeek = SneakPeekState()
    @Published var expandingView = ExpandedItem()

    /// Mirrors `Defaults[.hudReplacement]` so views can observe it.
    @Published private(set) var hudReplacement = Defaults[.hudReplacement]

    // MARK: Persisted state

    @AppStorage("firstLaunch") var firstLaunch = true
    @AppStorage("showWhatsNew") var showWhatsNew = true
    @AppStorage("musicLiveActivityEnabled") var musicLiveActivityEnabled = true
    @AppStorage("currentMicStatus") var currentMicStatus = true

    @AppStorage("alwaysShowTabs") var alwaysShowTabs = true {
        didSet { alwaysShowTabsDidChange() }
    }

    @AppStorage("openLastTabByDefault") var openLastTabByDefault = false {
        didSet {
            if openLastTabByDefault { alwaysShowTabs = true }
        }
    }

    @AppStorage("preferred_screen_uuid") var preferredScreenUUID: String? {
        didSet {
            guard !isMigratingScreen, preferredScreenUUID != oldValue else { return }
            if let preferredScreenUUID { selectedScreenUUID = preferredScreenUUID }
            NotificationCenter.default.post(name: .selectedScreenChanged, object: nil)
        }
    }

    // MARK: Private state

    private static let legacyScreenNameKey = "preferred_screen_name"
    private static let defaultSneakPeekDuration: TimeInterval = 1.8

    private var sneakPeekDuration = DynamacViewCoordinator.defaultSneakPeekDuration
    private var sneakPeekTask: Task<Void, Never>?
    private var expandingViewTask: Task<Void, Never>?
    private var hudEnableTask: Task<Void, Never>?
    private var isMigratingScreen = false
    private var cancellables: Set<AnyCancellable> = []

    // MARK: Init

    private init() {
        helloAnimationRunning = firstLaunch
        migrateLegacyScreenPreference()
        selectedScreenUUID = preferredScreenUUID ?? NSScreen.main?.displayUUID ?? ""
        observeHUDReplacement()
        observeAccessibilityChanges()
        verifyHUDReplacementStillAuthorized()
    }

    // MARK: Tabs

    func showEmpty() {
        currentView = .home
    }

    private func alwaysShowTabsDidChange() {
        guard !alwaysShowTabs else { return }
        openLastTabByDefault = false
        let shelfWouldOpen = Defaults[.openShelfByDefault] && !ShelfStateViewModel.shared.isEmpty
        if !shelfWouldOpen {
            currentView = .home
        }
    }

    // MARK: Sneak peek

    func toggleSneakPeek(
        status: Bool,
        type: SneakContentType,
        duration: TimeInterval = 1.5,
        value: CGFloat = 0,
        icon: String = ""
    ) {
        // Only music peeks are always allowed; HUD events need HUD replacement.
        if type != .music, !Defaults[.hudReplacement] { return }

        sneakPeekDuration = duration
        withAnimation(.smooth) {
            sneakPeek = SneakPeekState(show: status, type: type, value: value, icon: icon)
        }
        if type == .mic { currentMicStatus = value == 1 }
        scheduleSneakPeekHide(visible: status)
    }

    /// Decodes a `SharedSneakPeek` from the first value of the notification's userInfo.
    @objc func sneakPeekEvent(_ notification: Notification) {
        guard let payload = notification.userInfo?.first?.value else { return }
        let data: Data?
        switch payload {
        case let raw as Data: data = raw
        case let text as String: data = text.data(using: .utf8)
        default: data = nil
        }
        guard let data, let event = try? JSONDecoder().decode(SharedSneakPeek.self, from: data),
              let type = SneakContentType(rawValue: event.type) else { return }
        toggleSneakPeek(
            status: event.show,
            type: type,
            value: CGFloat(Double(event.value) ?? 0),
            icon: event.icon
        )
    }

    private func scheduleSneakPeekHide(visible: Bool) {
        sneakPeekTask?.cancel()
        sneakPeekTask = nil
        guard visible else {
            sneakPeekDuration = Self.defaultSneakPeekDuration
            return
        }
        let delay = sneakPeekDuration
        sneakPeekTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self else { return }
            withAnimation(.smooth) { self.sneakPeek.show = false }
            self.sneakPeekDuration = Self.defaultSneakPeekDuration
        }
    }

    // MARK: Expanding view

    func toggleExpandingView(
        status: Bool,
        type: SneakContentType,
        value: CGFloat = 0,
        browser: BrowserType = .chromium
    ) {
        expandingViewTask?.cancel()
        expandingViewTask = nil
        withAnimation(.smooth) {
            expandingView = ExpandedItem(show: status, type: type, value: value, browser: browser)
        }
        guard status else { return }
        let lifetime: TimeInterval = type == .download ? 2 : 2.4
        expandingViewTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(lifetime))
            guard !Task.isCancelled, let self else { return }
            withAnimation(.smooth) { self.expandingView.show = false }
        }
    }

    // MARK: Preferred screen

    /// Older builds stored the preferred display by name. Convert it once to a UUID.
    private func migrateLegacyScreenPreference() {
        let defaults = UserDefaults.standard
        guard preferredScreenUUID == nil,
              let legacyName = defaults.string(forKey: Self.legacyScreenNameKey) else { return }

        isMigratingScreen = true
        defer { isMigratingScreen = false }

        let match = NSScreen.screens.first { $0.localizedName == legacyName }
        preferredScreenUUID = (match ?? NSScreen.main)?.displayUUID
        defaults.removeObject(forKey: Self.legacyScreenNameKey)
    }

    // MARK: HUD replacement

    private func observeHUDReplacement() {
        Defaults.publisher(.hudReplacement)
            .map(\.newValue)
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] enabled in
                MainActor.assumeIsolated { self?.hudReplacementChanged(to: enabled) }
            }
            .store(in: &cancellables)
    }

    private func hudReplacementChanged(to enabled: Bool) {
        hudReplacement = enabled
        hudEnableTask?.cancel()
        hudEnableTask = nil

        guard enabled else {
            MediaKeyInterceptor.shared.stop()
            return
        }
        hudEnableTask = Task {
            let client = XPCHelperClient.shared
            var granted = await client.isAccessibilityAuthorized()
            if !granted {
                granted = await client.ensureAccessibilityAuthorization(promptIfNeeded: true)
            }
            guard !Task.isCancelled else { return }
            if !granted {
                Defaults[.hudReplacement] = false
            } else {
                await MediaKeyInterceptor.shared.start()
            }
        }
    }

    /// When trust changes while the setting is on, restart the tap without prompting.
    private func observeAccessibilityChanges() {
        NotificationCenter.default
            .publisher(for: .accessibilityAuthorizationChanged)
            .receive(on: DispatchQueue.main)
            .sink { _ in
                guard Defaults[.hudReplacement] else { return }
                Task { @MainActor in
                    MediaKeyInterceptor.shared.stop()
                    await MediaKeyInterceptor.shared.start()
                }
            }
            .store(in: &cancellables)
    }

    /// A setting left on without accessibility trust is switched off at launch.
    private func verifyHUDReplacementStillAuthorized() {
        guard Defaults[.hudReplacement] else { return }
        Task {
            if await !XPCHelperClient.shared.isAccessibilityAuthorized() {
                Defaults[.hudReplacement] = false
            }
        }
    }
}
