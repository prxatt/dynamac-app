//
//  AppDelegate+Windows.swift
//  Dynamac — creating, placing and discarding the notch panels.
//

import AppKit
import Defaults
import SwiftUI

extension AppDelegate {
    // MARK: Creation

    /// Builds a panel at the fixed `windowSize`. It is never resized to fit content
    /// (tight resizing crashed Auto Layout); the SwiftUI shell clips inside it.
    func createNotchPanelWindow(for screen: NSScreen, with viewModel: DynamacViewModel) -> NSWindow {
        let panel = DynamacNotchWindow(
            contentRect: NSRect(origin: .zero, size: windowSize),
            styleMask: [.borderless, .nonactivatingPanel, .utilityWindow],
            backing: .buffered,
            defer: false
        )

        let hosting = InteractiveNotchHostingView(
            rootView: ContentView().environmentObject(viewModel)
        )
        hosting.viewModel = viewModel
        panel.contentView = hosting

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        // Pass-through by default; NotchClickThrough turns input on over the chrome.
        panel.ignoresMouseEvents = true
        panel.acceptsMouseMovedEvents = true
        panel.contentMinSize = NSSize(width: 1, height: 1)
        panel.contentMaxSize = NSSize(width: windowSize.width * 2, height: windowSize.height * 2)
        panel.sharingType = Defaults[.hideFromScreenRecording] ? .none : .readWrite

        positionWindow(panel, on: screen, changeAlpha: false)
        panel.orderFrontRegardless()

        NotchSpaceManager.shared.notchSpace.windows.insert(panel)
        NotchClickThrough.shared.attach(window: panel, viewModel: viewModel)
        configureLockScreenPresence(of: panel)
        observeScreenChanges()
        return panel
    }

    /// A window moving to another display re-places the panel and refreshes click-through.
    private func observeScreenChanges() {
        guard windowScreenObserver == nil else { return }
        windowScreenObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeScreenNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            MainActor.assumeIsolated {
                guard let self, !self.isPlacingWindows, let moved = note.object as? NSWindow,
                      moved is DynamacNotchWindow else { return }
                self.adjustWindowPosition()
                NotchClickThrough.shared.refresh()
            }
        }
    }

    // MARK: Placement

    /// Centres the panel on `screen`, flush with the top edge. Changes the frame only
    /// when it differs by more than half a point, so repeated calls cause no churn.
    func positionWindow(
        _ window: NSWindow,
        on screen: NSScreen,
        viewModel: DynamacViewModel? = nil,
        changeAlpha: Bool = false
    ) {
        let screenFrame = screen.frame

        let size = windowSize
        let target = NSRect(
            x: screenFrame.origin.x + (screenFrame.width - size.width) / 2,
            y: screenFrame.origin.y + screenFrame.height - size.height,
            width: size.width,
            height: size.height
        )
        let current = window.frame
        if abs(current.origin.x - target.origin.x) > 0.5
            || abs(current.origin.y - target.origin.y) > 0.5
            || abs(current.size.width - target.size.width) > 0.5
            || abs(current.size.height - target.size.height) > 0.5 {
            window.setFrame(target, display: false)
        }

        if changeAlpha {
            window.alphaValue = 0
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.25
                window.animator().alphaValue = 1
            }
        } else {
            window.alphaValue = 1
        }

        window.hasShadow = false
        window.backgroundColor = .clear
        window.acceptsMouseMovedEvents = true
        // ignoresMouseEvents is owned by NotchClickThrough; never force it here.
        NotchClickThrough.shared.refresh()
    }

    // MARK: Screen configuration

    @objc func screenConfigurationDidChange() {
        let current = ScreenSignature.current()
        guard current != knownScreenLayout else { return }
        knownScreenLayout = current
        // Locked with panels removed: unlocking rebuilds them.
        if isScreenLocked, !Defaults[.showOnLockScreen] { return }

        // Next runloop turn, so AppKit has finished swapping its NSScreen objects.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.closeAllNotchWindows()
            self.adjustWindowPosition()
            self.setupDragDetectors()
        }
    }

    /// With "automatically switch display" on, the single panel is visible only on the
    /// preferred display.
    func applyAutomaticDisplaySwitching() {
        guard !Defaults[.showOnAllDisplays], let window else { return }
        let onPreferred = coordinator.selectedScreenUUID == coordinator.preferredScreenUUID
        window.alphaValue = onPreferred ? 1 : 0
    }

    // MARK: Placement of every panel

    @objc func adjustWindowPosition(changeAlpha: Bool = false) {
        guard !isPlacingWindows else { return }
        isPlacingWindows = true
        defer { isPlacingWindows = false }
        if Defaults[.showOnAllDisplays] {
            placeWindowsOnAllDisplays(changeAlpha: changeAlpha)
        } else {
            placeSingleWindow(changeAlpha: changeAlpha)
        }
    }

    private func placeWindowsOnAllDisplays(changeAlpha: Bool) {
        // Leaving single-display mode: drop the lone panel.
        if let single = window {
            discard(single)
            window = nil
        }

        let connected = Dictionary(
            NSScreen.screens.compactMap { screen in screen.displayUUID.map { ($0, screen) } },
            uniquingKeysWith: { first, _ in first }
        )

        for (uuid, panel) in windows where connected[uuid] == nil {
            discard(panel)
            windows[uuid] = nil
            viewModels[uuid]?.destroy()
            viewModels[uuid] = nil
        }

        for (uuid, screen) in connected {
            if let panel = windows[uuid], let model = viewModels[uuid] {
                refreshClosedSize(of: model, screenUUID: uuid)
                positionWindow(panel, on: screen, viewModel: model, changeAlpha: changeAlpha)
            } else {
                let model = DynamacViewModel(screenUUID: uuid)
                let panel = createNotchPanelWindow(for: screen, with: model)
                windows[uuid] = panel
                viewModels[uuid] = model
                positionWindow(panel, on: screen, viewModel: model, changeAlpha: changeAlpha)
            }
        }
    }

    private func placeSingleWindow(changeAlpha: Bool) {
        // Leaving multi-display mode: drop the per-display panels.
        if !windows.isEmpty {
            windows.values.forEach(discard)
            windows.removeAll()
            viewModels.values.forEach { $0.destroy() }
            viewModels.removeAll()
        }

        guard let screen = resolveSelectedScreen() else { return }
        let uuid = screen.displayUUID
        vm.screenUUID = uuid
        refreshClosedSize(of: vm, screenUUID: uuid)

        if window == nil {
            window = createNotchPanelWindow(for: screen, with: vm)
        }

        // Exactly one panel: close any stray bookkeeping entries.
        if let primary = window {
            for orphan in NotchSpaceManager.shared.notchSpace.windows where orphan !== primary {
                discard(orphan)
            }
            positionWindow(primary, on: screen, viewModel: vm, changeAlpha: changeAlpha)
        }
    }

    /// The preferred display if connected, otherwise the main one (which then becomes
    /// the preference, so the notch is never invisible forever).
    private func resolveSelectedScreen() -> NSScreen? {
        if let preferredUUID = coordinator.preferredScreenUUID,
           let preferred = NSScreen.screen(withUUID: preferredUUID) {
            coordinator.selectedScreenUUID = preferredUUID
            return preferred
        }
        guard let main = NSScreen.main ?? NSScreen.screens.first else { return nil }
        if let mainUUID = main.displayUUID {
            coordinator.selectedScreenUUID = mainUUID
            if coordinator.preferredScreenUUID == nil
                || NSScreen.screen(withUUID: coordinator.preferredScreenUUID ?? "") == nil {
                coordinator.preferredScreenUUID = mainUUID
            }
        }
        return main
    }

    /// Recomputes the closed size without touching open-state dimensions, which would
    /// shrink the hit panel under the open chrome.
    private func refreshClosedSize(of model: DynamacViewModel, screenUUID: String?) {
        let closed = getClosedNotchSize(screenUUID: screenUUID)
        if model.closedNotchSize != closed { model.closedNotchSize = closed }
        if model.notchState == .closed, model.notchSize != closed { model.notchSize = closed }
    }

    // MARK: Teardown

    /// Closes and forgets every panel. The primary view model survives for re-creation.
    func closeAllNotchWindows() {
        let all = Set(allPanelsIncludingBookkeeping())
        all.forEach(discard)
        window = nil
        windows.removeAll()
        viewModels.values.forEach { $0.destroy() }
        viewModels.removeAll()
    }

    private func allPanelsIncludingBookkeeping() -> [NSWindow] {
        var panels = Array(windows.values) + Array(NotchSpaceManager.shared.notchSpace.windows)
        if let window { panels.append(window) }
        return panels
    }

    private func discard(_ panel: NSWindow) {
        NotchClickThrough.shared.detach(window: panel)
        NotchSpaceManager.shared.notchSpace.windows.remove(panel)
        panel.orderOut(nil)
        panel.close()
    }
}
