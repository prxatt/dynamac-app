//
//  AppDelegate.swift
//  Dynamac — owns the notch windows and their lifecycle.
//
//  One borderless panel hosts one notch. By default there is exactly one panel;
//  with "show on all displays" there is one panel and one view model per display,
//  keyed by display UUID. The behaviour is split across extensions:
//  Windows, Presenting, LockScreen, DragDetection, Observers, Onboarding, SmokeReport.
//

import AppKit
import Combine
import Defaults
import KeyboardShortcuts
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    // MARK: Windows and view models

    /// Per-display panels and view models (multi-display mode), keyed by display UUID.
    var windows: [String: NSWindow] = [:]
    var viewModels: [String: DynamacViewModel] = [:]

    /// The single panel (single-display mode).
    var window: NSWindow?

    /// The primary view model. Used by the single panel, and by settings and shortcuts.
    let vm: DynamacViewModel = .init()
    let coordinator = DynamacViewCoordinator.shared

    // MARK: Supporting state

    /// Detectors for content dragged in from other apps, keyed by display UUID.
    var dragDetectors: [String: DragDetector] = [:]

    var onboardingWindowController: NSWindowController?
    var isScreenLocked = false

    /// Screen layout seen at the last change, to ignore no-op reconfigurations.
    var knownScreenLayout: [ScreenSignature] = []
    /// True while panels are being placed. A panel moving to a display posts a notification that
    /// would otherwise re-enter placement and create panels without end (seen as a stack overflow on wake).
    var isPlacingWindows = false

    /// Pending close scheduled by a previous toggle; cancelled by the next one.
    var closeNotchTask: Task<Void, Never>?

    var notificationTokens: [NSObjectProtocol] = []
    var distributedTokens: [NSObjectProtocol] = []
    var windowScreenObserver: NSObjectProtocol?
    var cancellables: Set<AnyCancellable> = []

    // MARK: NSApplicationDelegate

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationDidFinishLaunching(_ notification: Notification) {


        // One Dynamac process at a time: the newest launch wins.
        guard DynamacSingleInstance.claimOrHandOff() else { return }

        Defaults[.releaseName] = DynamacBrand.releaseName
        applyDynamacAppIcon()

        // Menu-bar agent. Settings and onboarding briefly promote the app while open.
        NSApp.setActivationPolicy(.accessory)

        // Keep launch light: these only start timers and background reads.
        _ = DynamacAccessibilityMonitor.shared
        DynamacStorage.performMaintenance()
        AgentsStatusBoard.shared.startPolling()
        // Anyone who connected agents before gets their hooks and launcher repaired quietly. The install is
        // idempotent: it rewrites nothing that is already right.
        if UserDefaults.standard.bool(forKey: "dynamacLiveStatusConfigured") {
            Task { _ = await DynamacAgentMCPSetup.install() }
        }
        MusicManager.shared.forceUpdate()

        if NSApp.isHidden { NSApp.unhide(nil) }
        registerObservers()
        registerShortcuts()

        knownScreenLayout = ScreenSignature.current()
        adjustWindowPosition()
        setupDragDetectors()
        if ProcessInfo.processInfo.environment["DYNAMAC_SMOKE_REPORT"] != nil { writeSmokeReport(tag: "launch") }

        if coordinator.firstLaunch {
            // Welcome first; the launch stinger plays when onboarding finishes.
            showOnboardingWindow()
        } else if MusicManager.shared.isNowPlayingDeprecated, Defaults[.mediaController] == .nowPlaying {
            showOnboardingWindow(step: .musicPermission)
        } else {
            maybePlayLaunchSoundForSystemBoot()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        tearDown()
    }

    /// Releases everything the app started, in no particular order.
    private func tearDown() {
        closeAllNotchWindows()
        cleanupDragDetectors()
        removeObservers()
        MusicManager.shared.destroy()
        XPCHelperClient.shared.stopMonitoringAccessibilityAuthorization()
        DynamacAccessibilityMonitor.shared.stop()
    }

    /// Dock click or a second launch of the same build: surface the notch, spawn nothing.
    /// With the menu bar icon hidden, opening Dynamac again from Finder or Spotlight is the way back to
    /// Settings and Quit, so it shows Settings as well as the notch.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        presentNotch(open: true)
        if !Defaults[.menubarIcon] { SettingsWindowController.shared.showWindow() }
        return false
    }

    func applicationDidBecomeActiveRefreshMusic() {
        MusicManager.shared.forceUpdate()
    }

    // MARK: Branding

    private func applyDynamacAppIcon() {
        guard let icon = DynamacBrand.icon.copy() as? NSImage else { return }
        icon.size = NSSize(width: 128, height: 128)
        NSApp.applicationIconImage = icon
    }
}
