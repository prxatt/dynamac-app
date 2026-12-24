//
//  DynamacActivationPolicy.swift
//  Dynamac — ref-counted Dock visibility (macos-app-skills activation pattern).
//

import AppKit

@MainActor
enum DynamacActivationPolicy {
    private static var windowCount = 0

    /// Call when a normal NSWindow (Settings, etc.) becomes user-facing.
    static func enter() {
        windowCount += 1
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Call when that window closes / hides. Restores accessory when last window gone.
    static func leave() {
        windowCount = max(0, windowCount - 1)
        guard windowCount == 0 else { return }
        // Defer so AppKit finishes key-window teardown.
        DispatchQueue.main.async {
            guard windowCount == 0 else { return }
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
