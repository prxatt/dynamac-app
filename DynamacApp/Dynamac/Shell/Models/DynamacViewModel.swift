//
//  DynamacViewModel.swift
//  Dynamac — open/closed state and geometry for one notch (one per display).
//

import AppKit
import AVFoundation
import Combine
import Defaults
import SwiftUI

final class DynamacViewModel: NSObject, ObservableObject {
    let coordinator = DynamacViewCoordinator.shared
    let detector = FullscreenMediaDetector.shared
    let animationLibrary = DynamacAnimations()
    let animation: Animation?
    let webcamManager = WebcamManager.shared

    var cancellables: Set<AnyCancellable> = []

    @Published var contentType: ContentType = .normal
    @Published private(set) var notchState: NotchState = .closed

    // Drag and drop targeting. `anyDropZoneTargeting` is the OR of the three flags.
    @Published var dragDetectorTargeting = false
    @Published var generalDropTargeting = false
    @Published var dropZoneTargeting = false
    @Published var dropEvent = false
    @Published private(set) var anyDropZoneTargeting = false

    /// True when the closed notch should hide (full-screen app on this display).
    @Published var hideOnClosed = true
    @Published var edgeAutoOpenActive = false
    @Published var isHoveringCalendar = false
    @Published var isBatteryPopoverActive = false

    // Mirrors of WorkoutSessionManager state so layout can react without observing it.
    @Published var isWorkoutActive = false
    @Published var isWorkoutLocked = false

    @Published var screenUUID: String?
    @Published var notchSize: CGSize
    @Published var closedNotchSize: CGSize

    @Published var isCameraExpanded = false
    @Published var isRequestingAuthorization = false

    // MARK: Init

    @MainActor
    init(screenUUID: String? = nil) {
        animation = DynamacAnimations.interactive
        let closed = getClosedNotchSize(screenUUID: screenUUID)
        notchSize = closed
        closedNotchSize = closed
        self.screenUUID = screenUUID
        super.init()

        observeDropTargeting()
        observeFullscreen()
    }

    deinit {
        destroy()
    }

    func destroy() {
        cancellables.removeAll()
    }

    // MARK: Derived geometry

    /// Height of the closed notch, or 0 when it should vanish on a screen without a housing.
    @MainActor
    var effectiveClosedNotchHeight: CGFloat {
        if hideOnClosed, !screenHasTopInset { return 0 }
        return closedNotchSize.height
    }

    /// Near-invisible strip under the closed notch that keeps the menu bar area hittable.
    @MainActor
    var chinHeight: CGFloat {
        guard Defaults[.hideTitleBar],
              let screen = targetScreen,
              notchState == .closed,
              effectiveClosedNotchHeight > 0 else { return 0 }
        let menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
        return max(0, menuBarHeight - effectiveClosedNotchHeight)
    }

    @MainActor
    private var targetScreen: NSScreen? {
        if let screenUUID, let screen = NSScreen.screen(withUUID: screenUUID) { return screen }
        return NSScreen.main
    }

    @MainActor
    private var screenHasTopInset: Bool {
        (targetScreen?.safeAreaInsets.top ?? 0) > 0
    }

    /// True when `position` (global coordinates) lies in the top strip occupied by the
    /// notch at its current size, centred on this model's screen.
    @MainActor
    func isMouseHovering(position: CGPoint = NSEvent.mouseLocation) -> Bool {
        guard let frame = getScreenFrame(screenUUID) else { return false }
        let strip = CGRect(
            x: frame.midX - notchSize.width / 2,
            y: frame.maxY - notchSize.height,
            width: notchSize.width,
            height: notchSize.height
        )
        return strip.contains(position)
    }

    // MARK: Open and close

    @MainActor
    func open() {
        // Size first, state second, so a single animation transaction interpolates the
        // shell from closed to open without an empty-frame intermediate.
        notchSize = openNotchSize(for: coordinator.currentView)
        notchState = .open
        // Gentle, change-gated music sync rather than a redraw storm on every open.
        MusicManager.shared.forceUpdate()
        NotificationCenter.default.post(name: .dynamacNotchDidOpen, object: nil)
    }

    /// Resize the open notch when the tab changes. Kept un-animated: animating identical
    /// footprints made the shell jiggle.
    @MainActor
    func applyOpenSizeForCurrentView() {
        guard notchState == .open else { return }
        notchSize = openNotchSize(for: coordinator.currentView)
    }

    @MainActor
    func close() {
        close(force: false)
    }

    /// - Parameter force: Esc path. Without it, an active share session keeps the notch open.
    @MainActor
    func close(force: Bool = false) {
        if SharingStateManager.shared.preventNotchClose, !force {
            applyOpenSizeForCurrentView()
            return
        }

        // Shrink first, then flip state, inside the caller's animation transaction.
        let closed = getClosedNotchSize(screenUUID: screenUUID)
        if notchSize != closed { notchSize = closed }
        if closedNotchSize != closed { closedNotchSize = closed }
        notchState = .closed
        isBatteryPopoverActive = false
        // The open tree stays mounted for a while after closing, so stop the camera here.
        if isCameraExpanded {
            webcamManager.stopSession()
            isCameraExpanded = false
        }
        coordinator.toggleSneakPeek(status: false, type: .music)
        edgeAutoOpenActive = false

        // Decide which tab the next open starts on.
        if let tab = tabForNextOpen() { coordinator.currentView = tab }
    }

    /// Shelf when it has items and opens by default, home unless the last tab is remembered, else no change.
    @MainActor
    private func tabForNextOpen() -> NotchViews? {
        if Defaults[.openShelfByDefault], !ShelfStateViewModel.shared.isEmpty { return .shelf }
        return coordinator.openLastTabByDefault ? nil : .home
    }

    /// Called when the first-launch hello finishes.
    @MainActor
    func closeHello() {
        withAnimation(DynamacAnimations.interactive) {
            coordinator.helloAnimationRunning = false
            close()
        }
    }

    // MARK: Camera

    /// What the camera button does for each authorization status.
    private enum CameraGate {
        case flipMirror
        case explainDenial
        case askPermission
    }

    private static let cameraGates: [AVAuthorizationStatus: CameraGate] = [
        .authorized: .flipMirror,
        .denied: .explainDenial,
        .restricted: .explainDenial,
        .notDetermined: .askPermission
    ]

    @MainActor
    func toggleCameraPreview() {
        if isRequestingAuthorization { return }
        guard let gate = Self.cameraGates[AVCaptureDevice.authorizationStatus(for: .video)] else { return }

        switch gate {
        case .flipMirror:
            flipMirror()
        case .explainDenial:
            presentCameraAccessAlert()
        case .askPermission:
            isRequestingAuthorization = true
            webcamManager.checkAndRequestVideoAuthorization()
            // Guard against re-entry while the system prompt is up.
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(2))
                self?.isRequestingAuthorization = false
            }
        }
    }

    /// Stops a running mirror, or starts one when a camera is there to use.
    @MainActor
    private func flipMirror() {
        let running = webcamManager.isSessionRunning
        let startable = !running && webcamManager.cameraAvailable
        guard running || startable else { return }
        if running {
            webcamManager.stopSession()
        } else {
            webcamManager.startSession()
        }
        withAnimation(animation) { isCameraExpanded = startable }
    }

    @MainActor
    private func presentCameraAccessAlert() {
        // An accessory app needs to become a regular one briefly to show a front alert.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.alertStyle = .informational
        alert.messageText = "Camera access needed"
        alert.informativeText = "DynaMac needs the camera to show the mirror. You can allow it in System Settings."
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")

        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
            NSWorkspace.shared.open(url)
        }

        NSApp.setActivationPolicy(.accessory)
        // Hand focus back to whatever the user was in before the alert.
        NSApplication.shared.deactivate()
    }

    // MARK: Observation

    private func observeDropTargeting() {
        Publishers.CombineLatest3($dragDetectorTargeting, $generalDropTargeting, $dropZoneTargeting)
            .map { $0 || $1 || $2 }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] targeting in
                self?.anyDropZoneTargeting = targeting
            }
            .store(in: &cancellables)
    }

    @MainActor
    private func observeFullscreen() {
        Publishers.CombineLatest(
            detector.$fullscreenStatus,
            Defaults.publisher(.hideNotchOption).map(\.newValue)
        )
        .map { [weak self] status, option -> Bool in
            guard option != .never else { return false }
            let uuid = self?.screenUUID ?? NSScreen.main?.displayUUID ?? ""
            return status[uuid] ?? false
        }
        .removeDuplicates()
        .receive(on: DispatchQueue.main)
        .sink { [weak self] shouldHide in
            withAnimation(.smooth) { self?.hideOnClosed = shouldHide }
        }
        .store(in: &cancellables)
    }
}
