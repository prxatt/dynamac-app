//
//  NotchNotifications.swift
//  Dynamac — internal notification names used by the shell, menus and settings.
//
//  The raw strings are part of the contract with settings views and tooling.
//

import Foundation

extension Notification.Name {
    /// Re-run the welcome tour from the menu bar.
    static let dynamacReviewWelcome = Notification.Name("DynamacReviewWelcome")

    // Posted by settings when a display-related preference changes.
    static let selectedScreenChanged = Notification.Name("SelectedScreenChanged")
    static let notchHeightChanged = Notification.Name("NotchHeightChanged")
    static let showOnAllDisplaysChanged = Notification.Name("showOnAllDisplaysChanged")
    static let automaticallySwitchDisplayChanged = Notification.Name("automaticallySwitchDisplayChanged")
    static let expandedDragDetectionChanged = Notification.Name("expandedDragDetectionChanged")

    /// Force the notch visible and open (menu bar, reopen, single-instance handoff).
    static let dynamacPresentNotch = Notification.Name("DynamacPresentNotch")
    /// The notch just opened; bring the panel forward without making it key.
    static let dynamacNotchDidOpen = Notification.Name("DynamacNotchDidOpen")
}
