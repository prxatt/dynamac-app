import AppKit
import SwiftUI

/// Presents and dismisses the full-screen Now Playing. One borderless window, built on demand and released on
/// dismiss, so it costs nothing while it is closed.
@MainActor
final class TakeoverController: ObservableObject {
    static let shared = TakeoverController()

    @Published private(set) var isActive = false
    private var window: TakeoverWindow?
    private var leaving = false

    private init() {}

    func present() {
        guard !isActive, let screen = Self.screenUnderPointer() else { return }
        isActive = true
        leaving = false

        let window = TakeoverWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.setFrame(screen.frame, display: false)
        window.level = .screenSaver
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.isReleasedWhenClosed = false
        window.onEscape = { [weak self] in self?.dismiss() }
        window.contentView = NSHostingView(rootView: TakeoverView(
            notchWidth: Self.notchWidth(of: screen),
            onClose: { [weak self] in self?.dismiss() }))
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)

        // The notch underneath closes quietly once the takeover has covered it.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            Self.closeNotches()
        }
    }

    /// The view animates itself back toward the notch; the window goes away when that has finished.
    func dismiss() {
        guard isActive, !leaving else { return }
        leaving = true
        NotificationCenter.default.post(name: .dynamacTakeoverWillLeave, object: nil)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(780))
            window?.orderOut(nil)
            window?.contentView = nil
            window = nil
            isActive = false
            leaving = false
        }
    }

    // MARK: Screens

    private static func screenUnderPointer() -> NSScreen? {
        let point = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) } ?? NSScreen.main
    }

    /// Width of the physical notch (or a sensible stand-in on Macs without one), where the reveal begins.
    private static func notchWidth(of screen: NSScreen) -> CGFloat {
        if screen.safeAreaInsets.top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            return max(120, screen.frame.width - left.width - right.width)
        }
        return 200
    }

    private static func closeNotches() {
        for window in NSApp.windows {
            (window.contentView as? InteractiveNotchHostingViewHitTesting)?.viewModel?.close(force: true)
        }
    }
}

extension Notification.Name {
    static let dynamacTakeoverWillLeave = Notification.Name("dynamacTakeoverWillLeave")
}

/// A borderless window that can take the keyboard, so Escape reaches it.
final class TakeoverWindow: NSWindow {
    var onEscape: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onEscape?() } else { super.keyDown(with: event) }
    }

    override func cancelOperation(_ sender: Any?) { onEscape?() }
}
