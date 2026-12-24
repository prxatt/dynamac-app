//
//  AppDelegate+Onboarding.swift
//  Dynamac — the welcome tour window.
//

import AppKit
import SwiftUI

extension AppDelegate {
    func showOnboardingWindow(step: OnboardingStep = .welcome, isReview: Bool = false) {
        if onboardingWindowController?.window?.isVisible != true {
            let window = Self.makeOnboardingWindow(closable: isReview)
            let hosting = NSHostingView(
                rootView: OnboardingView(
                    step: step,
                    isReview: isReview,
                    onFinish: { [weak self, weak window] in
                        // Seal first-launch state so hover and Now Playing never stay gated.
                        if !isReview { Self.sealFirstLaunch() }
                        window?.orderOut(nil)
                        window?.close()
                        self?.presentNotch(open: true)
                        if !isReview, step == .welcome { AudioPlayer.shared.fadeOutAndStop() }
                    },
                    onOpenSettings: { [weak window] in
                        if !isReview { Self.sealFirstLaunch() }
                        window?.close()
                        DispatchQueue.main.async { SettingsWindowController.shared.showWindow() }
                        if !isReview, step == .welcome { AudioPlayer.shared.fadeOutAndStop() }
                    }
                )
            )
            if !isReview, step == .welcome { playWelcomeSound(loopQuietly: true) }
            window.contentView = hosting
            let controller = NSWindowController(window: window)
            onboardingWindowController = controller
        }
        NSApp.activate(ignoringOtherApps: true)
        onboardingWindowController?.window?.orderFrontRegardless()
        onboardingWindowController?.window?.makeKey()
    }

    /// The tour's window: a fixed 400 x 600 glass card with no visible title bar.
    /// The review tour (opened from Settings) can be closed; the first-run tour cannot.
    private static func makeOnboardingWindow(closable: Bool) -> NSWindow {
        var style: NSWindow.StyleMask = [.titled, .fullSizeContentView]
        if closable { style.insert(.closable) }
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: NSSize(width: 400, height: 600)),
            styleMask: style,
            backing: .buffered,
            defer: false
        )
        window.title = "Welcome to DynaMac"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.identifier = NSUserInterfaceItemIdentifier(rawValue: "OnboardingWindow")
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }

    private static func sealFirstLaunch() {
        DynamacViewCoordinator.shared.firstLaunch = false
        DynamacViewCoordinator.shared.helloAnimationRunning = false
    }
}
