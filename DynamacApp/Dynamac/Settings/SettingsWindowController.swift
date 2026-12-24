import AppKit
import Sparkle
import SwiftUI

/// Owns the one Settings window. Nothing is built until the first time Settings is opened.
@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    static let shared = SettingsWindowController()

    private static let identifier = "DynamacSettingsWindow"
    private var updaterController: SPUStandardUpdaterController?
    private var hostingView: NSHostingView<SettingsView>?

    private init() {
        super.init(window: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("SettingsWindowController is created in code only")
    }

    /// Stores the updater. If the window already exists its content is rebuilt once to receive it.
    func setUpdaterController(_ controller: SPUStandardUpdaterController) {
        updaterController = controller
        hostingView?.rootView = SettingsView(updaterController: controller)
    }

    /// Shows the window with a Dock icon and menu bar, or raises it if it is already visible.
    func showWindow() {
        let window = makeWindowIfNeeded()
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func makeWindowIfNeeded() -> NSWindow {
        if let window { return window }

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: NSSize(width: 700, height: 600)),
            styleMask: [.titled, .fullSizeContentView, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false)
        window.title = "\(DynamacBrand.name) Settings"
        window.identifier = NSUserInterfaceItemIdentifier(Self.identifier)
        window.minSize = NSSize(width: 640, height: 420)
        window.titlebarAppearsTransparent = true
        // The title is in the sidebar already; the system one drew a ghosted outline over the glass.
        window.titleVisibility = .hidden
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false
        window.isExcludedFromWindowsMenu = false
        window.hidesOnDeactivate = false
        window.collectionBehavior.insert(.fullScreenAuxiliary)
        window.delegate = self

        let hosting = NSHostingView(rootView: SettingsView(updaterController: updaterController))
        hostingView = hosting
        window.contentView = hosting

        // Restore the saved frame; centre only the very first time.
        if !window.setFrameUsingName(Self.identifier) { window.center() }
        window.setFrameAutosaveName(Self.identifier)

        self.window = window
        return window
    }

    // MARK: NSWindowDelegate

    func windowDidBecomeKey(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}
