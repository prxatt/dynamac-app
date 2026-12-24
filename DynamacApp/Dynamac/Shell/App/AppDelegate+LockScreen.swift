//
//  AppDelegate+LockScreen.swift
//  Dynamac — lock and unlock handling.
//
//  With "show on lock screen" off, the notch windows are discarded when the screen
//  locks and re-created on unlock. With it on, the windows are delegated to the
//  SkyLight space for the duration of the lock.
//

import AppKit
import Defaults

extension AppDelegate {
    func onScreenLocked() {
        isScreenLocked = true
        if Defaults[.showOnLockScreen] {
            setSkyLight(enabled: true)
        } else {
            closeAllNotchWindows()
        }
    }

    func onScreenUnlocked() {
        isScreenLocked = false
        if Defaults[.showOnLockScreen] {
            // Undelegating right after unlock flickers; wait a beat.
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(150))
                guard let self, !self.isScreenLocked else { return }
                self.setSkyLight(enabled: false)
            }
        } else {
            adjustWindowPosition(changeAlpha: true)
            setupDragDetectors()
        }
    }

    /// Applies the right SkyLight state to a window as it is created.
    func configureLockScreenPresence(of window: NSWindow) {
        guard let panel = window as? DynamacNotchWindow else { return }
        if isScreenLocked, Defaults[.showOnLockScreen] {
            panel.enableSkyLight()
        } else {
            panel.disableSkyLight()
        }
    }

    private func setSkyLight(enabled: Bool) {
        let panels = (allPanels + windows.values + [window].compactMap { $0 })
        var seen = Set<ObjectIdentifier>()
        for case let panel as DynamacNotchWindow in panels where seen.insert(ObjectIdentifier(panel)).inserted {
            if enabled { panel.enableSkyLight() } else { panel.disableSkyLight() }
        }
    }

    /// Capture protection: `none` hides the panel from screenshots and recordings.
    func applySharingType(hidden: Bool) {
        let type: NSWindow.SharingType = hidden ? .none : .readWrite
        window?.sharingType = type
        windows.values.forEach { $0.sharingType = type }
    }
}
