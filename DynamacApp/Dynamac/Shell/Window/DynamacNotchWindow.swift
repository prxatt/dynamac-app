//
//  DynamacNotchWindow.swift
//  Dynamac — the borderless panel that hosts one notch.
//
//  The panel is a fixed size, sits flush with the top of its screen and floats
//  above normal windows. It ignores the mouse by default (full click-through);
//  `NotchClickThrough` flips that per window while the pointer is over chrome.
//
//  No private CGS space is used: a maximum-level private space still draws but
//  stops receiving hover and clicks on current macOS. The one private-space use
//  is SkyLight delegation, which exists only to show the notch on the lock screen.
//

import AppKit
import SkyLightWindow

class DynamacNotchWindow: NSPanel {
    private var isSkyLightDelegated = false

    override init(
        contentRect: NSRect,
        styleMask: NSWindow.StyleMask,
        backing: NSWindow.BackingStoreType,
        defer flag: Bool
    ) {
        super.init(contentRect: contentRect, styleMask: styleMask, backing: backing, defer: flag)
        configure()
    }

    private func configure() {
        // Appearance: a clear, borderless surface; SwiftUI draws everything.
        isOpaque = false
        backgroundColor = .clear
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        // Behaviour.
        isMovable = false
        hasShadow = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        ignoresMouseEvents = true
        appearance = NSAppearance(named: .darkAqua)
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [
            .fullScreenAuxiliary,
            .stationary,
            .canJoinAllSpaces,
            .ignoresCycle,
        ]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // MARK: - Lock screen

    /// Moves the window into the SkyLight lock-screen space. Safe to call repeatedly.
    func enableSkyLight() {
        guard !isSkyLightDelegated else { return }
        SkyLightOperator.shared.delegateWindow(self)
        isSkyLightDelegated = true
    }

    /// Takes the window back out of the SkyLight space. Safe to call repeatedly.
    func disableSkyLight() {
        guard isSkyLightDelegated else { return }
        SkyLightOperator.shared.undelegateWindow(self)
        isSkyLightDelegated = false
    }
}

extension SkyLightOperator {
    private typealias RemoveWindowsFromSpaces = @convention(c) (Int32, CFArray, CFArray) -> Int32

    /// Removes the window from the SkyLight space, resolving the private symbol at
    /// runtime. Does nothing if the symbol is unavailable.
    func undelegateWindow(_ window: NSWindow) {
        guard let handle = dlopen(
            "/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight",
            RTLD_NOW
        ), let symbol = dlsym(handle, "SLSRemoveWindowsFromSpaces") else {
            return
        }
        let remove = unsafeBitCast(symbol, to: RemoveWindowsFromSpaces.self)
        _ = remove(connection, [window.windowNumber] as CFArray, [space] as CFArray)
    }
}
