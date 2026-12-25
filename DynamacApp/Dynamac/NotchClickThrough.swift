//
//  NotchClickThrough.swift
//  Dynamac — pass-through for transparent panel chrome without killing hover/click.
//
//  Hits are restricted to the *physical* camera-housing notch when closed.
//  A full open-size NSWindow stays click-through outside that rect via
//  ignoresMouseEvents + NSHostingView.hitTest.
//

import AppKit
import Combine
import Defaults
import SwiftUI

@MainActor
final class NotchClickThrough {
    static let shared = NotchClickThrough()

    private struct Entry {
        weak var window: NSWindow?
        weak var viewModel: DynamacViewModel?
        var lastIgnores: Bool?
        var stateCancellable: AnyCancellable?
        /// Keep the open HUD interactive for a short beat after a forced open (menu item).
        var forceAcceptUntil: Date = .distantPast
        /// When true, force-accept also covers the closed drop band (file drag targeting).
        var forceAcceptAllowsClosed: Bool = false
    }

    private var entries: [ObjectIdentifier: Entry] = [:]
    private var pollTimer: Timer?
    /// Seconds between pointer checks. Fast near the notch so hover feels instant; slow elsewhere, which is where
    /// the pointer is nearly all day.
    private var pollInterval: TimeInterval = NotchClickThrough.nearInterval
    private static let nearInterval: TimeInterval = 1.0 / 30.0
    private static let farInterval: TimeInterval = 1.0 / 6.0
    private static let nearMargin: CGFloat = 90
    private var hoverOpenTask: Task<Void, Never>?

    private init() {}

    func attach(window: NSWindow, viewModel: DynamacViewModel) {
        let id = ObjectIdentifier(window)
        var entry = Entry(window: window, viewModel: viewModel)
        entry.stateCancellable = viewModel.$notchState
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                guard let self else { return }
                if state == .open {
                    self.forceAccept(window: window, for: 0.45)
                } else {
                    // Drop any leftover force-accept so the transparent slab can't hover-open early.
                    self.clearForceAccept(window: window)
                }
                self.updateAll()
            }
        entries[id] = entry
        ensurePolling()
        window.ignoresMouseEvents = true
        window.acceptsMouseMovedEvents = true
        if let hosting = window.contentView as? InteractiveNotchHostingViewHitTesting {
            hosting.viewModel = viewModel
        }
        update(entryID: id)
    }

    func detach(window: NSWindow) {
        let id = ObjectIdentifier(window)
        if var entry = entries[id] {
            entry.stateCancellable?.cancel()
            window.ignoresMouseEvents = true
        }
        entries.removeValue(forKey: id)
        if entries.isEmpty {
            stopPolling()
            hoverOpenTask?.cancel()
            hoverOpenTask = nil
        }
    }

    /// Call after presentNotch / Open Notch Bubble so the open panel is instantly interactive.
    /// `allowWhileClosed` keeps the closed drop band mouse-receptive during a file drag (NotchDrop).
    func forceAccept(window: NSWindow, for duration: TimeInterval = 0.5, allowWhileClosed: Bool = false) {
        let id = ObjectIdentifier(window)
        guard var entry = entries[id] else {
            window.ignoresMouseEvents = false
            return
        }
        entry.forceAcceptUntil = Date().addingTimeInterval(duration)
        entry.forceAcceptAllowsClosed = allowWhileClosed
        entry.lastIgnores = false
        entries[id] = entry
        window.ignoresMouseEvents = false
        window.acceptsMouseMovedEvents = true
    }

    func clearForceAccept(window: NSWindow) {
        let id = ObjectIdentifier(window)
        guard var entry = entries[id] else { return }
        entry.forceAcceptUntil = .distantPast
        entry.forceAcceptAllowsClosed = false
        entries[id] = entry
    }

    func refresh() {
        updateAll()
    }

    /// True when the global pointer is over this VM’s hover-open / chrome rect.
    func isPointerOverChrome(viewModel: DynamacViewModel) -> Bool {
        entries.values.contains { entry in
            guard let w = entry.window, entry.viewModel === viewModel else { return false }
            return Self.mouseIsOverNotchChrome(NSEvent.mouseLocation, vm: viewModel, window: w)
        }
    }

    private func ensurePolling() {
        guard pollTimer == nil else { return }
        let t = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateAll() }
        }
        t.tolerance = pollInterval * 0.25
        RunLoop.main.add(t, forMode: .common)
        pollTimer = t
    }

    private func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    private func updateAll() {
        let mouse = NSEvent.mouseLocation
        let keys = Array(entries.keys)
        for id in keys {
            update(entryID: id, mouse: mouse)
        }
        entries = entries.filter { $0.value.window != nil }
        let near = entries.values.contains { entry in
            guard let frame = entry.window?.frame else { return false }
            return frame.insetBy(dx: -Self.nearMargin, dy: -Self.nearMargin).contains(mouse)
        }
        let wanted = near ? Self.nearInterval : Self.farInterval
        if wanted != pollInterval, !entries.isEmpty {
            pollInterval = wanted
            stopPolling()
            ensurePolling()
        }
        if entries.isEmpty {
            stopPolling()
            hoverOpenTask?.cancel()
            hoverOpenTask = nil
        }
    }

    private func update(entryID: ObjectIdentifier, mouse: NSPoint? = nil) {
        guard var entry = entries[entryID],
              let window = entry.window,
              let viewModel = entry.viewModel
        else {
            entries.removeValue(forKey: entryID)
            return
        }

        let point = mouse ?? NSEvent.mouseLocation
        let over = Self.mouseIsOverNotchChrome(point, vm: viewModel, window: window)
        let forceActive = Date() < entry.forceAcceptUntil
        // Geometry only — never unlock the full transparent slab because a drop
        // session is active (that blocked distant file drags across the top of the display).
        let overDropBand = Self.mouseIsOverClosedDropBand(point, vm: viewModel, window: window)

        let shouldIgnore: Bool = {
            if viewModel.notchState == .open {
                // Open: only the open card (+ sticky edge). forceAccept must not steal the screen.
                return !over && !Self.mouseNearOpenSticky(point, vm: viewModel, window: window)
            }
            // Closed: physical housing only; modest drop pad only while a force-drop session
            // is live *and* the pointer is actually in that pad (not “anyDropZoneTargeting globally”).
            if forceActive && entry.forceAcceptAllowsClosed {
                return !(over || overDropBand)
            }
            return !over
        }()

        let ignoresChanged = entry.lastIgnores != shouldIgnore
        if ignoresChanged {
            entry.lastIgnores = shouldIgnore
            entries[entryID] = entry
            window.ignoresMouseEvents = shouldIgnore
            if !shouldIgnore {
                window.acceptsMouseMovedEvents = true
                if over, viewModel.notchState == .closed {
                    NotificationCenter.default.post(name: .dynamacPointerOverNotch, object: nil)
                }
            }
        } else {
            entries[entryID] = entry
        }

        if !shouldIgnore, over, viewModel.notchState == .closed, Defaults[.openNotchOnHover] {
            scheduleHoverOpen(viewModel: viewModel)
        } else if viewModel.notchState == .closed, !over {
            hoverOpenTask?.cancel()
            hoverOpenTask = nil
        }
    }

    private func scheduleHoverOpen(viewModel: DynamacViewModel) {
        guard hoverOpenTask == nil else { return }
        guard Defaults[.openNotchOnHover] else { return }
        let delay = min(max(Defaults[.minimumHoverDuration], 0.08), 0.45)
        hoverOpenTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            defer { hoverOpenTask = nil }
            guard viewModel.notchState == .closed, Defaults[.openNotchOnHover] else { return }
            // Re-check: pointer must still be *inside* the physical notch.
            guard Self.stillOverClosedNotch(viewModel: viewModel) else { return }
            withAnimation(DynamacAnimations.interactive) {
                viewModel.open()
            }
            if let window = entries.values.first(where: { $0.viewModel === viewModel })?.window {
                forceAccept(window: window, for: 0.45)
            }
        }
    }

    private static func stillOverClosedNotch(viewModel: DynamacViewModel) -> Bool {
        shared.entries.values.contains { entry in
            guard let w = entry.window, entry.viewModel === viewModel else { return false }
            return mouseIsOverNotchChrome(NSEvent.mouseLocation, vm: viewModel, window: w)
        }
    }

    // MARK: - Geometry

    /// Closed: system camera-housing notch only. Open: open card bounds.
    static func mouseIsOverNotchChrome(_ point: NSPoint, vm: DynamacViewModel, window: NSWindow) -> Bool {
        guard let rect = hitRect(for: vm, window: window) else { return false }
        if rect.contains(point) { return true }
        if vm.notchState == .open, let screen = window.screen ?? NSScreen.main {
            return closedPhysicalNotchRect(screen: screen, window: window, vm: vm).contains(point)
        }
        return false
    }

    /// Public hit rect (screen coordinates) for hosting-view hit testing.
    static func hitRect(for vm: DynamacViewModel, window: NSWindow) -> CGRect? {
        let screen = window.screen
            ?? vm.screenUUID.flatMap { NSScreen.screen(withUUID: $0) }
            ?? NSScreen.main
        guard let screen else { return nil }
        let sf = screen.frame

        if vm.notchState == .open {
            // Open card in screen coords — match centered window content (includes header tabs).
            let w = max(vm.notchSize.width + 20, 1)
            let h = max(vm.notchSize.height + 12, 1)
            let midX = window.frame.midX
            return CGRect(x: midX - w / 2, y: sf.maxY - h, width: w, height: h)
        }

        return closedPhysicalNotchRect(screen: screen, window: window, vm: vm)
    }

    /// Modest pad around the camera housing for closed-state *targeted* drops only.
    /// Keep small — large inflate made distant top-screen drags feel “near the notch”.
    static func closedDropBandRect(for vm: DynamacViewModel, window: NSWindow) -> CGRect? {
        let screen = window.screen
            ?? vm.screenUUID.flatMap { NSScreen.screen(withUUID: $0) }
            ?? NSScreen.main
        guard let screen else { return nil }
        let physical = closedPhysicalNotchRect(screen: screen, window: window, vm: vm)
        let inflateW: CGFloat = 12
        let inflateH: CGFloat = 8
        return physical.insetBy(dx: -inflateW, dy: -inflateH)
    }

    static func mouseIsOverClosedDropBand(_ point: NSPoint, vm: DynamacViewModel, window: NSWindow) -> Bool {
        guard let rect = closedDropBandRect(for: vm, window: window) else { return false }
        return rect.contains(point)
    }

    /// Live system metrics for the black camera notch — never expanded wings / chin / full panel.
    private static func closedPhysicalNotchRect(
        screen: NSScreen,
        window: NSWindow,
        vm: DynamacViewModel
    ) -> CGRect {
        let sf = screen.frame

        // Preferred: status-area padding defines the housing between left and right menu bar zones.
        if let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea,
           left.width > 1,
           right.width > 1
        {
            let x = sf.minX + left.width
            // Inset 1pt so the clock / control-center edges never count as “over notch”.
            let width = max(sf.width - left.width - right.width - 2, 1)
            let height: CGFloat = {
                if screen.safeAreaInsets.top > 0 {
                    return screen.safeAreaInsets.top
                }
                // Cap hard — never let a bad preference expand the hover strip down the menu bar.
                return min(max(vm.closedNotchSize.height, 1), 38)
            }()
            return CGRect(x: x + 1, y: sf.maxY - height, width: width, height: height)
        }

        // Non-notched display: tight top-center band only (cap size).
        let w = min(max(vm.closedNotchSize.width, 1), 200)
        let h = min(max(vm.effectiveClosedNotchHeight > 0 ? vm.effectiveClosedNotchHeight : vm.closedNotchSize.height, 1), 28)
        let midX = window.frame.midX
        return CGRect(x: midX - w / 2, y: sf.maxY - h, width: w, height: h)
    }

    /// Minimal open stickiness so UI doesn’t freeze one pixel past the card edge mid-gesture.
    private static func mouseNearOpenSticky(_ point: NSPoint, vm: DynamacViewModel, window: NSWindow) -> Bool {
        guard var rect = hitRect(for: vm, window: window) else { return false }
        rect = rect.insetBy(dx: -6, dy: -6)
        return rect.contains(point) || mouseIsOverNotchChrome(point, vm: vm, window: window)
    }
}

/// Protocol for hosting views that need a VM for hit testing.
@MainActor
protocol InteractiveNotchHostingViewHitTesting: AnyObject {
    var viewModel: DynamacViewModel? { get set }
}

extension Notification.Name {
    /// Pointer is over the physical notch and the panel just accepted mouse events.
    static let dynamacPointerOverNotch = Notification.Name("dynamacPointerOverNotch")
}
