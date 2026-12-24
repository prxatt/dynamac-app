//
//  ContentView+Hover.swift
//  Dynamac — hover, open/close latches and the click-outside monitor.
//
//  Pointer position is verified against the physical notch with global coordinates
//  (via `NotchClickThrough`) rather than trusting SwiftUI: `onHover` emits spurious
//  exits while the shell animates between sizes.
//

import AppKit
import Defaults
import SwiftUI

extension ContentView {
    // MARK: Pointer queries

    /// The panel hosting this notch's view model.
    func windowForThisNotch() -> NSWindow? {
        NSApp.windows.first {
            ($0.contentView as? InteractiveNotchHostingViewHitTesting)?.viewModel === vm
        }
    }

    /// Closed: the physical housing or the drop band around it.
    func pointerOverClosedDropReceptor() -> Bool {
        guard let window = windowForThisNotch() else {
            return NotchClickThrough.shared.isPointerOverChrome(viewModel: vm)
        }
        let pointer = NSEvent.mouseLocation
        return NotchClickThrough.mouseIsOverNotchChrome(pointer, vm: vm, window: window)
            || NotchClickThrough.mouseIsOverClosedDropBand(pointer, vm: vm, window: window)
    }

    func pointerOverOpenChrome() -> Bool {
        NotchClickThrough.shared.isPointerOverChrome(viewModel: vm)
    }

    // MARK: Opening

    func doOpen(requireChrome: Bool = true) {
        // Hover and tap must land on the physical notch; drop-to-shelf may open without it.
        if requireChrome, vm.notchState == .closed {
            guard NotchClickThrough.shared.isPointerOverChrome(viewModel: vm) else { return }
        }
        // Latches that swallow the false hover exits fired while the tree rebuilds.
        ignoreHoverExitUntil = Date().addingTimeInterval(0.32)
        openLatchUntil = Date().addingTimeInterval(0.26)
        // The shell's own open spring drives the size; a bouncier one here made the reveal pop.
        withAnimation(openSpring) {
            vm.open()
        }
    }

    // MARK: Hover

    /// Single owner of hover open and close.
    func handleHover(_ hovering: Bool) {
        // Ignore hover only while the first-launch hello is actually on screen.
        if coordinator.firstLaunch && coordinator.helloAnimationRunning { return }

        if hovering { handleHoverEnter() } else { handleHoverExit() }
    }

    private func handleHoverEnter() {
        guard NotchClickThrough.shared.isPointerOverChrome(viewModel: vm) else {
            if isHovering { handleHover(false) }
            return
        }

        if !isHovering {
            isHovering = true
            if vm.notchState == .closed { hapticTick += 1 }
        }
        if vm.notchState == .closed { warmUpOpenTree() }

        guard vm.notchState == .closed, hoverTask == nil else { return }
        let delay = min(max(Defaults[.minimumHoverDuration], 0.08), 0.45)
        hoverTask = Task(priority: .userInitiated) {
            try? await Task.sleep(for: .seconds(delay))
            await MainActor.run {
                guard !Task.isCancelled else { return }
                hoverTask = nil
                guard isHovering,
                      vm.notchState == .closed,
                      !coordinator.sneakPeek.show,
                      Defaults[.openNotchOnHover],
                      NotchClickThrough.shared.isPointerOverChrome(viewModel: vm) else { return }
                doOpen(requireChrome: true)
            }
        }
    }

    /// Builds the open tree while the hover delay runs, and drops it again a while after the pointer leaves.
    func warmUpOpenTree() {
        warmReleaseTask?.cancel()
        warmReleaseTask = nil
        if !warmOpen { warmOpen = true }
    }

    func scheduleWarmRelease() {
        warmReleaseTask?.cancel()
        warmReleaseTask = Task {
            try? await Task.sleep(for: .seconds(8))
            await MainActor.run {
                guard !Task.isCancelled, vm.notchState == .closed, !isHovering else { return }
                warmOpen = false
            }
        }
    }

    private func handleHoverExit() {
        isHovering = false
        if vm.notchState == .closed { scheduleWarmRelease() }
        hoverTask?.cancel()
        hoverTask = nil

        guard canCloseFromHover() else { return }
        guard Date() >= ignoreHoverExitUntil, Date() >= openLatchUntil else { return }

        hoverTask = Task(priority: .userInitiated) {
            try? await Task.sleep(for: .milliseconds(200))
            await MainActor.run {
                guard !Task.isCancelled else { return }
                hoverTask = nil
                guard !isHovering, canCloseFromHover(),
                      Date() >= openLatchUntil else { return }
                // Re-check with global coordinates: the pointer may be back on the chrome.
                if NotchClickThrough.shared.isPointerOverChrome(viewModel: vm) {
                    isHovering = true
                    return
                }
                withAnimation(closeSpring) {
                    vm.close()
                }
            }
        }
    }

    /// Everything that keeps an open notch open against a hover exit.
    private func canCloseFromHover() -> Bool {
        vm.notchState == .open
            && Defaults[.openNotchOnHover]
            && !vm.isBatteryPopoverActive
            && IntentPlanBoard.shared.itemSheet == nil
            && !SharingStateManager.shared.preventNotchClose
            // An explicitly selected agent context stays open for reading.
            && coordinator.agentContextSelection == nil
            // Explicit opens make the panel key; keep it open for keyboard users.
            && windowForThisNotch()?.isKeyWindow != true
    }

    // MARK: Delayed closes

    /// Closes shortly after a share flow or the battery popover ends, if nothing else
    /// holds the notch open. Waits 280 ms so a pointer returning to the chrome wins.
    func scheduleCloseAfterSharing() {
        guard vm.notchState == .open, !isHovering, !vm.isBatteryPopoverActive else { return }
        pendingCloseTask?.cancel()
        pendingCloseTask = Task {
            try? await Task.sleep(for: .milliseconds(280))
            await MainActor.run {
                guard !Task.isCancelled else { return }
                pendingCloseTask = nil
                guard vm.notchState == .open,
                      !isHovering,
                      !vm.isBatteryPopoverActive,
                      !SharingStateManager.shared.preventNotchClose,
                      coordinator.agentContextSelection == nil,
                      windowForThisNotch()?.isKeyWindow != true,
                      !pointerOverOpenChrome() else { return }
                withAnimation(closeSpring) {
                    vm.close()
                }
            }
        }
    }

    func notchStateDidChange(to newState: NotchState) {
        gestureProgress = 0
        if newState == .open {
            // Do not clear isHovering on close: that raced re-open (open, close, enter, open).
            ignoreHoverExitUntil = Date().addingTimeInterval(0.32)
            openLatchUntil = Date().addingTimeInterval(0.26)
        } else {
            pendingCloseTask?.cancel()
            pendingCloseTask = nil
            openedByDrag = false
            scheduleWarmRelease()
        }
    }

    // MARK: Escape and teardown

    func handleExitCommand() {
        guard vm.notchState == .open,
              IntentPlanBoard.shared.itemSheet == nil,
              !SharingStateManager.shared.preventNotchClose else { return }
        withAnimation(closeSpring) { vm.close(force: true) }
        windowForThisNotch()?.resignKey()
    }

    func teardown() {
        removeOutsideClickMonitor()
        hoverTask?.cancel()
        hoverTask = nil
        pendingCloseTask?.cancel()
        pendingCloseTask = nil
        dropCloseTask?.cancel()
        dropCloseTask = nil
    }

    // MARK: Click outside

    /// Collapses the open notch when the user clicks anywhere outside Dynamac's chrome.
    /// Global monitors never see events inside the app, so clicks on the panel itself
    /// are left to the click-through logic.
    func installOutsideClickMonitor() {
        guard outsideClickMonitor == nil else { return }
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [vm] _ in
            // Global monitors can deliver off the main thread; hop before touching the model.
            DispatchQueue.main.async {
                guard vm.notchState == .open else { return }
                // Editing is deliberate work, not a glance: the form closes itself.
                guard IntentPlanBoard.shared.itemSheet == nil else { return }
                guard !SharingStateManager.shared.preventNotchClose else { return }
                guard !vm.isBatteryPopoverActive else { return }
                if NotchClickThrough.shared.isPointerOverChrome(viewModel: vm) { return }
                withAnimation(DynamacAnimations.close) {
                    vm.close()
                }
            }
        }
    }

    func removeOutsideClickMonitor() {
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
        }
        outsideClickMonitor = nil
    }
}
