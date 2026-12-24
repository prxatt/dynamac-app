//
//  AppDelegate+DragDetection.swift
//  Dynamac — opens the Shelf when content is dragged to the notch from another app.
//

import AppKit
import Defaults
import SwiftUI

extension AppDelegate {
    // MARK: Set-up and teardown

    func cleanupDragDetectors() {
        dragDetectors.values.forEach { $0.stopMonitoring() }
        dragDetectors.removeAll()
    }

    /// Rebuilds detectors: one per display in multi-display mode, otherwise one for the
    /// panel's current screen (falling back to the selected screen, then the main one).
    func setupDragDetectors() {
        cleanupDragDetectors()
        if !Defaults[.expandedDragDetection] { return }

        let targets: [NSScreen]
        if Defaults[.showOnAllDisplays] {
            targets = NSScreen.screens
        } else {
            let selectedScreen = NSScreen.screen(withUUID: coordinator.selectedScreenUUID)
            let screen = window?.screen ?? selectedScreen ?? NSScreen.main
            targets = screen.map { [$0] } ?? []
        }
        targets.forEach(installDragDetector(for:))
    }

    private func installDragDetector(for screen: NSScreen) {
        guard let uuid = screen.displayUUID else { return }
        let detector = DragDetector(notchRegion: Self.dropProbeRect(on: screen))
        // Global monitors are not guaranteed to call back on the main thread.
        detector.onDragEntersNotchRegion = { [weak self] in
            Task { @MainActor in self?.handleDragEntersNotchRegion(screenUUID: uuid) }
        }
        detector.startMonitoring()
        dragDetectors[uuid] = detector
    }

    // MARK: Geometry

    /// Tight band around the camera housing (or a small stand-in on displays without one),
    /// padded by 6 pt. Deliberately never the open-notch footprint: that slab used to open
    /// the notch during unrelated file drags.
    static func dropProbeRect(on screen: NSScreen) -> CGRect {
        let frame = screen.frame
        let pad: CGFloat = 6

        if let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea,
           left.width > 1, right.width > 1 {
            let height = screen.safeAreaInsets.top > 0 ? screen.safeAreaInsets.top : 32
            let housing = CGRect(
                x: frame.minX + left.width + 1,
                y: frame.maxY - height,
                width: max(frame.width - left.width - right.width - 2, 1),
                height: height
            )
            return housing.insetBy(dx: -pad, dy: -pad)
        }

        let width: CGFloat = 160
        let height: CGFloat = 28
        return CGRect(
            x: frame.midX - width / 2 - pad,
            y: frame.maxY - height - pad,
            width: width + pad * 2,
            height: height + pad * 2
        )
    }

    // MARK: Reaction

    private func handleDragEntersNotchRegion(screenUUID uuid: String) {
        guard Defaults[.dynamacShelf], let screen = NSScreen.screen(withUUID: uuid) else { return }

        // The callback can arrive late: confirm the pointer is still in the probe.
        let pointer = NSEvent.mouseLocation
        guard Self.dropProbeRect(on: screen).contains(pointer) else { return }

        if Defaults[.showOnAllDisplays] {
            guard let model = viewModels[uuid], let panel = windows[uuid],
                  isPointerOnNotch(pointer, model: model, panel: panel) else { return }
            openShelf(on: model, panel: panel)
        } else if let panel = window,
                  (panel.screen?.displayUUID ?? coordinator.selectedScreenUUID) == uuid,
                  isPointerOnNotch(pointer, model: vm, panel: panel) {
            openShelf(on: vm, panel: panel)
        }
    }

    /// Requires the drop band or the notch chrome too, so an open panel isn't propped
    /// open by an off-target drag.
    private func isPointerOnNotch(_ pointer: NSPoint, model: DynamacViewModel, panel: NSWindow) -> Bool {
        NotchClickThrough.mouseIsOverClosedDropBand(pointer, vm: model, window: panel)
            || NotchClickThrough.mouseIsOverNotchChrome(pointer, vm: model, window: panel)
    }

    private func openShelf(on model: DynamacViewModel, panel: NSWindow) {
        coordinator.currentView = .shelf
        withAnimation(DynamacAnimations.interactive) {
            model.open()
        }
        NotchClickThrough.shared.forceAccept(window: panel, for: 0.6, allowWhileClosed: true)
    }
}
