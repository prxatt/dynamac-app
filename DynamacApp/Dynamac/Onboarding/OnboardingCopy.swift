import Foundation

/// Words and symbols for one optional setup screen.
struct OnboardingCopy {
    let symbol: String
    let title: String
    let detail: String
    let privacyNote: String
    let tagline: String

    static func forStep(_ step: OnboardingStep, canRequestAccessibility: Bool = true) -> OnboardingCopy? {
        switch step {
        case .cameraPermission:
            return OnboardingCopy(
                symbol: "camera.fill",
                title: "A mirror, when you need it.",
                detail: "Glance at yourself from the notch before a call.",
                privacyNote: "Shows a live preview only. DynaMac never records or stores video.",
                tagline: "Check yourself\nbefore you join.")
        case .calendarPermission:
            return OnboardingCopy(
                symbol: "calendar",
                title: "Your day, in Intent.",
                detail: "See, create and edit events without leaving the notch.",
                privacyNote: "Calendar access is optional and stays on your Mac. Local to-dos and Focus work without it.",
                tagline: "")
        case .remindersPermission:
            return OnboardingCopy(
                symbol: "checklist",
                title: "Bring your reminders.",
                detail: "Scheduled Apple Reminders appear beside events, and you can mark them complete.",
                privacyNote: "Local to-dos need no access at all.",
                tagline: "")
        case .locationPermission:
            return OnboardingCopy(
                symbol: "location.fill",
                title: "Weather for your day.",
                detail: "Show the forecast beside your plans, for where you are.",
                privacyNote: "Only a place rounded to about 10 km goes to Open-Meteo, a weather service. Skip this and pick a city in Settings, or leave weather off.",
                tagline: "")
        case .accessibilityPermission:
            if canRequestAccessibility {
                return OnboardingCopy(
                    symbol: "accessibility",
                    title: "Connect your agent windows.",
                    detail: "DynaMac reads the titles of supported agent windows and their visible context indicators.",
                    privacyNote: "No screen recording. No text-field contents are read.",
                    tagline: "Agent windows,\nright in the notch.")
            }
            return OnboardingCopy(
                symbol: "accessibility",
                title: "Connect LIVE status instead.",
                detail: "Window access is not available here, so agents can report what they are doing through LIVE status.",
                privacyNote: "No screen recording. No text-field contents are read.",
                tagline: "LIVE status\nfrom your agents.")
        case .agentLiveStatus:
            return OnboardingCopy(
                symbol: "point.3.connected.trianglepath.dotted",
                title: "See what's working.",
                detail: "Connect Cursor, Claude and Codex so LIVE task labels report. Click an agent to see its usage and context.",
                privacyNote: "Status is stored on your Mac. Review it any time in Settings > Connections.",
                tagline: "")
        default:
            return nil
        }
    }
}
