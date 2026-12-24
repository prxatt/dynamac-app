import Foundation
import Observation

/// Drives the welcome flow. In review mode nothing is requested, installed or saved.
@MainActor
@Observable
final class OnboardingModel {
    private(set) var flow: OnboardingFlow
    private(set) var isBusy = false
    private(set) var alreadyGranted = false
    var musicSelection: MediaControllerType

    @ObservationIgnored private let services: OnboardingServices

    init(step: OnboardingStep, isReview: Bool, services: OnboardingServices = .live) {
        self.flow = OnboardingFlow(step: step, isReview: isReview)
        self.services = services
        let saved = services.savedMusicChoice()
        let deprecated = services.nowPlayingDeprecated()
        self.musicSelection = (deprecated && saved == .nowPlaying) ? .appleMusic : saved
    }

    var step: OnboardingStep { flow.step }
    var isReview: Bool { flow.isReview }
    var footnote: String? { flow.footnote }

    /// The sources the user can pick from on this Mac.
    var musicChoices: [MediaControllerType] {
        let deprecated = services.nowPlayingDeprecated()
        return MediaControllerType.allCases.filter { !(deprecated && $0 == .nowPlaying) }
    }

    func goBack() {
        guard !isBusy else { return }
        flow.goBack()
        refreshGrantState()
    }

    func next() {
        guard !isBusy else { return }
        flow.advance()
        refreshGrantState()
    }

    /// "Not now": move on without asking for anything.
    func skipStep() { next() }

    /// Looks up whether the current screen's permission is already in place.
    func refreshGrantState() {
        switch step {
        case .cameraPermission: alreadyGranted = services.cameraAuthorized()
        case .calendarPermission: alreadyGranted = services.eventsAuthorized()
        case .remindersPermission: alreadyGranted = services.remindersAuthorized()
        case .locationPermission: alreadyGranted = services.locationAuthorized()
        default: alreadyGranted = false
        }
    }

    func primaryTitle(accessTrusted: Bool, canRequestAccess: Bool) -> String {
        if isReview && step != .finished { return "Next" }
        switch step {
        case .cameraPermission, .calendarPermission, .remindersPermission, .locationPermission:
            return isBusy ? "Checking…" : (alreadyGranted ? "Continue" : "Allow access")
        case .accessibilityPermission:
            return (accessTrusted || !canRequestAccess) ? "Continue" : "Open Settings"
        case .agentLiveStatus:
            return isBusy ? "Connecting…" : "Connect agents"
        default:
            return "Continue"
        }
    }

    /// Runs the current screen's main action. Ignored while another request is in flight.
    func performPrimary() async {
        guard !isBusy else { return }
        if flow.isReview {
            flow.advance()
            refreshGrantState()
            return
        }
        switch step {
        case .cameraPermission:
            if alreadyGranted { return advanceAfterGrant() }
            await run { .init(granted: await self.services.requestCamera()) }
        case .calendarPermission:
            if alreadyGranted { return advanceAfterGrant() }
            await run { .init(granted: try await self.services.requestEvents()) }
        case .remindersPermission:
            if alreadyGranted { return advanceAfterGrant() }
            await run { .init(granted: try await self.services.requestReminders()) }
        case .locationPermission:
            if alreadyGranted { return advanceAfterGrant() }
            await run { .init(granted: await self.services.requestLocation()) }
        case .accessibilityPermission:
            let state = services.accessibilityState()
            if state.trusted || !state.canRequest {
                advanceAfterGrant()
            } else {
                // The user finishes in System Settings and comes back; the button then reads Continue.
                services.requestAccessibility()
            }
        case .agentLiveStatus:
            await run {
                let result = await self.services.installAgents()
                return result.success ? .granted : .failed(result.message)
            }
        case .musicPermission:
            services.saveMusicChoice(musicSelection)
            advanceAfterGrant()
        default:
            next()
        }
    }

    private func advanceAfterGrant() {
        flow.apply(.granted)
        refreshGrantState()
    }

    private func run(_ work: () async throws -> OnboardingRequestOutcome) async {
        isBusy = true
        let outcome: OnboardingRequestOutcome
        do { outcome = try await work() } catch { outcome = .failed(error.localizedDescription) }
        isBusy = false
        flow.apply(outcome)
        refreshGrantState()
    }
}

private extension OnboardingRequestOutcome {
    init(granted: Bool) { self = granted ? .granted : .notGranted }
}
