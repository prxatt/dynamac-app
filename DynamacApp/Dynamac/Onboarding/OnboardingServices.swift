import AVFoundation
import CoreLocation
import Defaults
import EventKit
import Foundation

/// Everything the welcome flow asks of the system, gathered so a tour never touches any of it.
struct OnboardingServices {
    var cameraAuthorized: @MainActor () -> Bool
    var requestCamera: @MainActor () async -> Bool
    var eventsAuthorized: @MainActor () -> Bool
    var remindersAuthorized: @MainActor () -> Bool
    var requestEvents: @MainActor () async throws -> Bool
    var requestReminders: @MainActor () async throws -> Bool
    var locationAuthorized: @MainActor () -> Bool
    var requestLocation: @MainActor () async -> Bool
    var accessibilityState: @MainActor () -> (trusted: Bool, canRequest: Bool)
    var requestAccessibility: @MainActor () -> Void
    var installAgents: @MainActor () async -> DynamacAgentMCPSetup.InstallResult
    var saveMusicChoice: @MainActor (MediaControllerType) -> Void
    var nowPlayingDeprecated: @MainActor () -> Bool
    var savedMusicChoice: @MainActor () -> MediaControllerType

    /// Talks to the real system. Services such as EventKit are created only when a request is made.
    static let live = OnboardingServices(
        cameraAuthorized: { AVCaptureDevice.authorizationStatus(for: .video) == .authorized },
        requestCamera: { await AVCaptureDevice.requestAccess(for: .video) },
        eventsAuthorized: { CalendarService.hasFullAccess(to: .event) },
        remindersAuthorized: { CalendarService.hasFullAccess(to: .reminder) },
        requestEvents: { try await CalendarService().requestAccess(to: .event) },
        requestReminders: { try await CalendarService().requestAccess(to: .reminder) },
        locationAuthorized: { LocationPermissionRequester.isAuthorized },
        requestLocation: {
            // The user said yes to weather here, so it is switched on with the permission.
            let granted = await LocationPermissionRequester.shared.request()
            if granted { Defaults[.weatherEnabled] = true }
            return granted
        },
        accessibilityState: {
            let monitor = DynamacAccessibilityMonitor.shared
            return (monitor.isTrusted, monitor.canRequestAccessibility)
        },
        requestAccessibility: { DynamacAccessibilityMonitor.shared.requestAccess(force: true) },
        installAgents: { await DynamacAgentMCPSetup.install() },
        saveMusicChoice: { choice in
            Defaults[.mediaController] = choice
            NotificationCenter.default.post(name: .mediaControllerChanged, object: nil)
        },
        nowPlayingDeprecated: { MusicManager.shared.isNowPlayingDeprecated },
        savedMusicChoice: { Defaults[.mediaController] })
}


/// Asks for location once and reports the answer. Used only by the welcome flow.
@MainActor
final class LocationPermissionRequester: NSObject, CLLocationManagerDelegate {
    static let shared = LocationPermissionRequester()
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<Bool, Never>?
    private var timeout: Task<Void, Never>?

    static var isAuthorized: Bool {
        let status = CLLocationManager().authorizationStatus
        return status == .authorizedAlways || status == .authorized
    }

    func request() async -> Bool {
        let status = manager.authorizationStatus
        if status == .authorizedAlways || status == .authorized { return true }
        if status == .denied || status == .restricted { return false }
        manager.delegate = self
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            manager.requestWhenInUseAuthorization()
            // macOS may never answer (no prompt shown); the welcome screen must not stay busy for good.
            timeout = Task { [weak self] in
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled else { return }
                self?.finish(false)
            }
        }
    }

    private func finish(_ granted: Bool) {
        timeout?.cancel()
        timeout = nil
        continuation?.resume(returning: granted)
        continuation = nil
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        guard status != .notDetermined else { return }
        let granted = status == .authorizedAlways || status == .authorized
        Task { @MainActor in self.finish(granted) }
    }
}
