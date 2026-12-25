//
//  AppDelegate+Observers.swift
//  Dynamac — notification, setting and shortcut wiring.
//

import AppKit
import Combine
import Defaults
import KeyboardShortcuts
import SwiftUI

extension AppDelegate {
    // MARK: Registration

    func registerObservers() {
        observe(NSApplication.didBecomeActiveNotification) { delegate in
            delegate.applicationDidBecomeActiveRefreshMusic()
        }
        // Dynamac has no windows of its own to hide; if something hides the app, the notch must come back.
        observe(NSApplication.didHideNotification) { _ in
            DispatchQueue.main.async { NSApp.unhide(nil) }
        }
        observe(NSApplication.didChangeScreenParametersNotification) { delegate in
            delegate.screenConfigurationDidChange()
        }

        // Menu bar, reopen and tooling.
        observe(.dynamacReviewWelcome) { $0.showOnboardingWindow(isReview: true) }
        observe(.dynamacPresentNotch) { $0.presentNotch(open: true) }
        observe(.dynamacNotchDidOpen) { $0.orderPanelsFront() }

        // Settings that move or rebuild windows.
        observe(.selectedScreenChanged) { delegate in
            delegate.adjustWindowPosition(changeAlpha: true)
            delegate.setupDragDetectors()
        }
        observe(.notchHeightChanged) { delegate in
            delegate.adjustWindowPosition()
            delegate.setupDragDetectors()
        }
        observe(.showOnAllDisplaysChanged) { delegate in
            delegate.adjustWindowPosition(changeAlpha: true)
            delegate.setupDragDetectors()
        }
        observe(.automaticallySwitchDisplayChanged) { $0.applyAutomaticDisplaySwitching() }
        observe(.expandedDragDetectionChanged) { $0.setupDragDetectors() }

        // Distributed: single-instance handoff, tooling, lock screen.
        observeDistributed(DynamacSingleInstance.activateNotification) { $0.presentNotch(open: true) }
        observeDistributed(Notification.Name("com.dynamac.app.presentAndTest")) { delegate in
            delegate.presentNotch(open: true)
            if ProcessInfo.processInfo.environment["DYNAMAC_SMOKE_REPORT"] != nil { delegate.writeSmokeReport(tag: "present") }
        }
        observeDistributed(Notification.Name("com.apple.screenIsLocked")) { $0.onScreenLocked() }
        observeDistributed(Notification.Name("com.apple.screenIsUnlocked")) { $0.onScreenUnlocked() }

        // Capture protection follows the setting live.
        Defaults.publisher(.hideFromScreenRecording)
            .map(\.newValue)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] hidden in
                MainActor.assumeIsolated { self?.applySharingType(hidden: hidden) }
            }
            .store(in: &cancellables)
    }

    func removeObservers() {
        for token in notificationTokens { NotificationCenter.default.removeObserver(token) }
        for token in distributedTokens { DistributedNotificationCenter.default().removeObserver(token) }
        notificationTokens.removeAll()
        distributedTokens.removeAll()
        if let windowScreenObserver { NotificationCenter.default.removeObserver(windowScreenObserver) }
        windowScreenObserver = nil
        cancellables.removeAll()
        closeNotchTask?.cancel()
        closeNotchTask = nil
        KeyboardShortcuts.disable(.toggleSneakPeek, .toggleNotchOpen)
    }

    private func observe(_ name: Notification.Name, _ action: @escaping @MainActor (AppDelegate) -> Void) {
        let token = NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { action(self) }
            }
        }
        notificationTokens.append(token)
    }

    private func observeDistributed(_ name: Notification.Name, _ action: @escaping @MainActor (AppDelegate) -> Void) {
        let token = DistributedNotificationCenter.default().addObserver(
            forName: name,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { action(self) }
            }
        }
        distributedTokens.append(token)
    }

    // MARK: Shortcuts

    func registerShortcuts() {
        KeyboardShortcuts.onKeyDown(for: .toggleSneakPeek) { [weak self] in
            Task { @MainActor in self?.toggleSneakPeekShortcut() }
        }
        KeyboardShortcuts.onKeyDown(for: .toggleNotchOpen) { [weak self] in
            Task { @MainActor in self?.toggleNotchShortcut() }
        }
    }

    private func toggleSneakPeekShortcut() {
        if Defaults[.sneakPeekStyles] == .inline {
            let showing = coordinator.expandingView.show && coordinator.expandingView.type == .music
            coordinator.toggleExpandingView(status: !showing, type: .music)
        } else {
            coordinator.toggleSneakPeek(
                status: !coordinator.sneakPeek.show,
                type: .music,
                duration: 3.0
            )
        }
    }

    /// Opens the notch on the display under the pointer, or closes it if already open.
    private func toggleNotchShortcut() {
        closeNotchTask?.cancel()
        closeNotchTask = nil

        let target = viewModelUnderPointer()
        switch target.notchState {
        case .closed:
            presentNotch(open: true)
        case .open:
            withAnimation(DynamacAnimations.interactive) {
                target.close()
            }
        }
    }

    /// The view model of the screen containing the mouse (multi-display), else the primary.
    func viewModelUnderPointer() -> DynamacViewModel {
        guard Defaults[.showOnAllDisplays] else { return vm }
        let pointer = NSEvent.mouseLocation
        for screen in NSScreen.screens where screen.frame.contains(pointer) {
            if let uuid = screen.displayUUID, let model = viewModels[uuid] { return model }
        }
        return vm
    }
}
