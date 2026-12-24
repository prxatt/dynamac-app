import Foundation

/// Every screen of the welcome flow, in order. The host starts it at `.welcome` or `.musicPermission`.
enum OnboardingStep: Int, CaseIterable, Comparable {
    case welcome
    case intentIntroduction
    case shelfIntroduction
    case extrasIntroduction
    case cameraPermission
    case calendarPermission
    case remindersPermission
    case locationPermission
    case accessibilityPermission
    case agentLiveStatus
    case musicPermission
    case finished

    static func < (lhs: OnboardingStep, rhs: OnboardingStep) -> Bool { lhs.rawValue < rhs.rawValue }

    var isIntroduction: Bool { self <= .extrasIntroduction }

    /// 1 through 7 for the optional setup screens, nil elsewhere.
    var setupNumber: Int? {
        guard self >= .cameraPermission, self <= .musicPermission else { return nil }
        return rawValue - OnboardingStep.cameraPermission.rawValue + 1
    }

    static let setupCount = 7
}
