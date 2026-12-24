//
//  PanScrollMonitorView.swift
//  Dynamac — turns trackpad and wheel scrolling over one window into a pan.
//

import AppKit
import SwiftUI

/// Invisible view that listens for scroll-wheel events delivered to its window and
/// reports them as an accumulated pan along one axis.
struct PanScrollMonitorView: NSViewRepresentable {
    let direction: PanDirection
    let threshold: CGFloat
    let action: (CGFloat, NSEvent.Phase) -> Void

    func makeNSView(context: Context) -> PanScrollMonitorNSView {
        PanScrollMonitorNSView()
    }

    func updateNSView(_ view: PanScrollMonitorNSView, context: Context) {
        view.direction = direction
        view.threshold = threshold
        view.action = action
    }

    static func dismantleNSView(_ view: PanScrollMonitorNSView, coordinator: ()) {
        view.teardown()
    }
}

final class PanScrollMonitorNSView: NSView {
    var direction: PanDirection = .down
    var threshold: CGFloat = 4
    var action: ((CGFloat, NSEvent.Phase) -> Void)?

    private static let axisDominance: CGFloat = 1.5
    private static let noiseFloor: CGFloat = 0.2
    private static let wheelScale: CGFloat = 8
    private static let idleTimeout: Duration = .milliseconds(300)

    private var monitor: Any?
    private var accumulated: CGFloat = 0
    private var hasBegun = false
    private var idleTask: Task<Void, Never>?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        teardown()
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
            return event
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func teardown() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        idleTask?.cancel()
        idleTask = nil
        accumulated = 0
        hasBegun = false
    }

    deinit {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        idleTask?.cancel()
    }

    // MARK: - Scroll handling

    @MainActor
    private func handle(_ event: NSEvent) {
        guard let window, event.window === window else { return }

        // Convert to finger travel in screen space (y down), undoing natural scrolling.
        let inverted: CGFloat = event.isDirectionInvertedFromDevice ? 1 : -1
        let scale: CGFloat = event.hasPreciseScrollingDeltas ? 1 : Self.wheelScale
        let dx = event.scrollingDeltaX * inverted * scale
        let dy = event.scrollingDeltaY * inverted * scale

        let endedByPhase = event.phase == .ended || event.phase == .cancelled
            || event.momentumPhase == .ended

        let primary = direction.isHorizontal ? abs(dx) : abs(dy)
        let cross = direction.isHorizontal ? abs(dy) : abs(dx)
        let dominant = primary > cross * Self.axisDominance

        if dominant, primary >= Self.noiseFloor {
            accumulated = max(0, accumulated + direction.signed(deltaX: dx, deltaY: dy))
            if !hasBegun, accumulated >= threshold {
                hasBegun = true
                action?(accumulated, .began)
            } else if hasBegun {
                action?(accumulated, .changed)
            }
            scheduleIdleEnd()
        }

        if endedByPhase { finish() }
    }

    private func scheduleIdleEnd() {
        idleTask?.cancel()
        idleTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.idleTimeout)
            guard !Task.isCancelled else { return }
            self?.finish()
        }
    }

    private func finish() {
        idleTask?.cancel()
        idleTask = nil
        if hasBegun {
            action?(accumulated, .ended)
        }
        accumulated = 0
        hasBegun = false
    }
}
