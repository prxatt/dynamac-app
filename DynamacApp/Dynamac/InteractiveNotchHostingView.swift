//
//  InteractiveNotchHostingView.swift
//  Dynamac — NSHostingView that does not drive NSWindow min/max content size
//  and only hit-tests the physical notch / open card (not the full transparent panel).
//

import AppKit
import SwiftUI

final class InteractiveNotchHostingView<Content: View>: NSHostingView<Content>, InteractiveNotchHostingViewHitTesting {
    weak var viewModel: DynamacViewModel?

    required init(rootView: Content) {
        super.init(rootView: rootView)
        configureStableSizing()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func configureStableSizing() {
        sizingOptions = []
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override var acceptsFirstResponder: Bool {
        true
    }

    override var intrinsicContentSize: NSSize {
        windowSize
    }

    /// Transparent regions of the fixed windowSize panel must NOT absorb the mouse.
    /// Open HUD (tabs / gear) lives at the *top* of this hosting view — handle both
    /// flipped and unflipped local coords so header clicks never miss.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let vm = viewModel else {
            return super.hitTest(point)
        }
        guard isHot(at: point, vm: vm) else {
            return nil
        }
        return super.hitTest(point)
    }

    private func isHot(at point: NSPoint, vm: DynamacViewModel) -> Bool {
        let b = bounds
        guard b.width > 1, b.height > 1 else { return false }

        if vm.notchState == .open {
            let w = min(max(vm.notchSize.width + 48, 300), b.width)
            let h = min(max(vm.notchSize.height + 24, 120), b.height)
            let x = (b.width - w) / 2
            // Accept either AppKit origin (bottom-left) or flipped SwiftUI host (top-left).
            let unflipped = CGRect(x: x, y: b.height - h, width: w, height: h).insetBy(dx: -8, dy: -8)
            let flipped = CGRect(x: x, y: 0, width: w, height: h).insetBy(dx: -8, dy: -8)
            return unflipped.contains(point) || flipped.contains(point)
        }

        // Closed: physical camera notch only (+ tiny pad). Do not expand to windowSize.
        let size = closedHotSize(in: b, vm: vm)
        let pad: CGFloat = 4
        let w = min(size.width + pad * 2, b.width)
        let h = min(size.height + pad, b.height)
        let x = (b.width - w) / 2
        let unflipped = CGRect(x: x, y: b.height - h, width: w, height: h)
        let flipped = CGRect(x: x, y: 0, width: w, height: h)
        return unflipped.contains(point) || flipped.contains(point)
    }

    private func closedHotSize(in bounds: CGRect, vm: DynamacViewModel) -> CGSize {
        if let screen = window?.screen
            ?? vm.screenUUID.flatMap({ NSScreen.screen(withUUID: $0) })
            ?? NSScreen.main,
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea,
           left.width > 1,
           right.width > 1
        {
            let w = max(screen.frame.width - left.width - right.width - 2, 1)
            let h: CGFloat = screen.safeAreaInsets.top > 0
                ? screen.safeAreaInsets.top
                : min(max(vm.closedNotchSize.height, 1), 38)
            return CGSize(width: min(w, bounds.width), height: min(h, bounds.height))
        }

        let w = min(max(vm.closedNotchSize.width, 1), min(200, bounds.width))
        let closedH = vm.effectiveClosedNotchHeight > 0
            ? vm.effectiveClosedNotchHeight
            : vm.closedNotchSize.height
        let h = min(max(closedH, 1), min(28, bounds.height))
        return CGSize(width: w, height: h)
    }
}
