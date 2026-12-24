//
//  AppDelegate+Presenting.swift
//  Dynamac — opening the notch from menus and shortcuts.
//

import AppKit
import Defaults
import SwiftUI

extension AppDelegate {
    /// Every panel currently on screen, in either display mode.
    var allPanels: [NSWindow] {
        Defaults[.showOnAllDisplays] ? Array(windows.values) : [window].compactMap { $0 }
    }

    /// Orders panels front without making them key; key storms stutter the panel.
    func orderPanelsFront() {
        allPanels.forEach { $0.orderFrontRegardless() }
    }

    /// Explicit user intent (menu bar, reopen, shortcut): show, open and make key.
    func presentNotch(open: Bool = true) {
        for panel in allPanels {
            panel.alphaValue = 1
            panel.orderFrontRegardless()
        }
        if !Defaults[.showOnAllDisplays] {
            window?.makeKey()
        }
        guard open else { return }

        let target = viewModelUnderPointer()
        let targetWindow: NSWindow? = Defaults[.showOnAllDisplays]
            ? target.screenUUID.flatMap { windows[$0] }
            : window

        withAnimation(DynamacAnimations.interactive) {
            target.open()
        }
        if let targetWindow {
            NotchClickThrough.shared.forceAccept(window: targetWindow, for: 0.6)
        }
        targetWindow?.makeKey()
        targetWindow?.orderFrontRegardless()
        NotchClickThrough.shared.refresh()
    }

    // MARK: Launch stinger

    /// The welcome music is 47 s, cut where the first musical phrase resolves. During onboarding it keeps
    /// playing until the tour ends, repeating softly if the tour takes longer.
    func playWelcomeSound(loopQuietly: Bool = false) {
        AudioPlayer.shared.play(
            fileName: "dynamac-launch",
            fileExtension: "m4a",
            extraHoldSeconds: 1,
            loopQuietly: loopQuietly
        )
        LaunchSoundPolicy.markPlayedForCurrentBoot()
    }

    /// Opt-in stinger, once per OS boot. Never runs during onboarding.
    func maybePlayLaunchSoundForSystemBoot() {
        guard LaunchSoundPolicy.shouldPlayOnAppLaunch(isFirstLaunchOnboarding: false) else { return }
        DispatchQueue.main.async { [weak self] in
            self?.playWelcomeSound()
        }
    }
}
