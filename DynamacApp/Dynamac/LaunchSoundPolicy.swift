//
//  LaunchSoundPolicy.swift
//  Optional launch stinger once per macOS boot (user toggle, default off).
//

import Defaults
import Foundation

enum LaunchSoundPolicy {
    /// Stable id for the current OS boot (`kern.boottime`).
    static func currentBootIdentifier() -> Double? {
        var boottime = timeval()
        var size = MemoryLayout<timeval>.stride
        let result = sysctlbyname("kern.boottime", &boottime, &size, nil, 0)
        guard result == 0 else { return nil }
        return Double(boottime.tv_sec) + Double(boottime.tv_usec) / 1_000_000.0
    }

    /// True when this OS boot has not yet played (or recorded) the stinger.
    static func isNewSystemBoot(storedBootId: Double) -> Bool {
        guard let bootId = currentBootIdentifier() else { return false }
        // Compare with a tiny epsilon — timeval can be read as Double.
        return abs(bootId - storedBootId) > 0.000_001
    }

    /// Should we play the launch stinger for a normal app launch (not onboarding)?
    /// - Toggle must be on
    /// - Skip while first-launch onboarding is still active
    /// - Only once per OS boot
    static func shouldPlayOnAppLaunch(isFirstLaunchOnboarding: Bool) -> Bool {
        guard Defaults[.playLaunchSoundOnSystemBoot] else { return false }
        guard !isFirstLaunchOnboarding else { return false }
        let stored = Defaults[.lastLaunchSoundBootIdentifier]
        return isNewSystemBoot(storedBootId: stored)
    }

    /// Record that the stinger was played (or intentionally skipped) for this boot.
    static func markPlayedForCurrentBoot() {
        guard let bootId = currentBootIdentifier() else { return }
        Defaults[.lastLaunchSoundBootIdentifier] = bootId
    }
}
