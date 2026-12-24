import Foundation

/// What happened when a setup screen asked the system for something.
enum OnboardingRequestOutcome: Equatable {
    case granted
    case notGranted
    case failed(String)
}

/// Pure navigation rules for the welcome flow. No UI, no system calls.
struct OnboardingFlow: Equatable {
    static let notGrantedMessage = "Access wasn't enabled. You can choose Not now and continue."

    let startStep: OnboardingStep
    let isReview: Bool
    private(set) var step: OnboardingStep
    private(set) var footnote: String?

    init(step: OnboardingStep = .welcome, isReview: Bool = false) {
        self.startStep = step
        self.isReview = isReview
        self.step = step
    }

    /// Back is hidden on the screen the flow began on.
    var canGoBack: Bool { step > startStep }

    var isLastStep: Bool { step == .finished }

    mutating func advance() {
        guard let next = OnboardingStep(rawValue: step.rawValue + 1) else { return }
        step = next
        footnote = nil
    }

    mutating func goBack() {
        guard canGoBack, let previous = OnboardingStep(rawValue: step.rawValue - 1) else { return }
        step = previous
        footnote = nil
    }

    /// Moves on only when the request succeeded; otherwise stays and records why.
    mutating func apply(_ outcome: OnboardingRequestOutcome) {
        switch outcome {
        case .granted: advance()
        case .notGranted: footnote = Self.notGrantedMessage
        case .failed(let message): footnote = message
        }
    }

    mutating func setFootnote(_ text: String?) { footnote = text }

    /// Whether choosing the primary button may touch the system (requests, installs, saved choices).
    var performsRealWork: Bool { !isReview }
}
