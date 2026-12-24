import Foundation

/// User-facing recovery without guessing that every rebuilt binary lost its grant.
enum AccessibilityRecoveryState: Equatable {
    case ready, sandboxRestricted, differentCopy, adHocBuild, waiting, needsPermission

    static func resolve(trusted: Bool, canonicalCopy: Bool, adHocSigned: Bool, awaitingGrant: Bool, sandboxed: Bool = false) -> Self {
        if sandboxed { return .sandboxRestricted }
        if trusted { return .ready }
        if !canonicalCopy { return .differentCopy }
        if adHocSigned { return .adHocBuild }
        return awaitingGrant ? .waiting : .needsPermission
    }

    var title: String {
        switch self {
        case .ready: return "Accessibility is ready"
        case .sandboxRestricted: return "Window reading is unavailable"
        case .differentCopy: return "Open the installed DynaMac"
        case .adHocBuild: return "Review Accessibility access"
        case .waiting: return "Waiting for your permission"
        case .needsPermission: return "Enable DynaMac in Accessibility"
        }
    }

    var hint: String {
        switch self {
        case .ready: return "DynaMac can read agent windows. LIVE tasks come from the agent connection."
        case .sandboxRestricted: return "Window reading is not available in this build. LIVE tasks and explicitly reported context still work through the agent connection."
        case .differentCopy: return "Open DynaMac from Applications, then check its Accessibility permission. Another copy may have a separate grant."
        case .adHocBuild: return "This development build has an ad-hoc signature. Its permission may need to be renewed after rebuilding."
        case .waiting: return "Enable DynaMac in the access pane, then return and choose Check again."
        case .needsPermission: return "Open access settings and enable DynaMac. If it is already on, quit and reopen DynaMac, then check again. macOS may need the saved grant renewed."
        }
    }
}
