//
//  ClosedNotchSizing.swift
//  Dynamac — how big the closed notch is on a given display.
//

import AppKit
import Defaults

/// Screen facts the closed-notch calculation needs, separated from `NSScreen` so
/// the rules can be exercised without a display.
struct ClosedNotchScreenMetrics {
    var frame: CGRect
    var visibleFrame: CGRect
    var safeAreaTop: CGFloat
    var auxiliaryLeftWidth: CGFloat?
    var auxiliaryRightWidth: CGFloat?

    @MainActor
    init(screen: NSScreen) {
        frame = screen.frame
        visibleFrame = screen.visibleFrame
        safeAreaTop = screen.safeAreaInsets.top
        auxiliaryLeftWidth = screen.auxiliaryTopLeftArea?.width
        auxiliaryRightWidth = screen.auxiliaryTopRightArea?.width
    }

    init(
        frame: CGRect,
        visibleFrame: CGRect,
        safeAreaTop: CGFloat,
        auxiliaryLeftWidth: CGFloat?,
        auxiliaryRightWidth: CGFloat?
    ) {
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.safeAreaTop = safeAreaTop
        self.auxiliaryLeftWidth = auxiliaryLeftWidth
        self.auxiliaryRightWidth = auxiliaryRightWidth
    }

    var menuBarHeight: CGFloat { frame.maxY - visibleFrame.maxY }
}

/// User preferences feeding the closed-notch height.
struct ClosedNotchHeightSettings {
    var notchHeightMode: WindowHeightMode
    var nonNotchHeightMode: WindowHeightMode
    var notchHeight: CGFloat
    var nonNotchHeight: CGFloat

    static var current: ClosedNotchHeightSettings {
        ClosedNotchHeightSettings(
            notchHeightMode: Defaults[.notchHeightMode],
            nonNotchHeightMode: Defaults[.nonNotchHeightMode],
            notchHeight: Defaults[.notchHeight],
            nonNotchHeight: Defaults[.nonNotchHeight]
        )
    }
}

enum ClosedNotchSizing {
    /// Width used on displays without a camera housing.
    static let fallbackWidth: CGFloat = 185

    static func size(
        for metrics: ClosedNotchScreenMetrics,
        settings: ClosedNotchHeightSettings
    ) -> CGSize {
        CGSize(width: width(for: metrics), height: height(for: metrics, settings: settings))
    }

    /// The gap between the two top auxiliary areas is the housing; it is used as is,
    /// without padding, so any oversize hides under the glass.
    static func width(for metrics: ClosedNotchScreenMetrics) -> CGFloat {
        guard let left = metrics.auxiliaryLeftWidth, let right = metrics.auxiliaryRightWidth else {
            return fallbackWidth
        }
        return metrics.frame.width - left - right
    }

    static func height(
        for metrics: ClosedNotchScreenMetrics,
        settings: ClosedNotchHeightSettings
    ) -> CGFloat {
        let housing = metrics.safeAreaTop
        if housing > 0 {
            switch settings.notchHeightMode {
            case .matchRealNotchSize:
                return housing
            case .matchMenuBar:
                return min(housing, metrics.menuBarHeight)
            case .custom:
                // Never taller than the physical housing.
                return min(max(settings.notchHeight, 1), housing)
            }
        }
        return settings.nonNotchHeightMode == .matchMenuBar
            ? metrics.menuBarHeight
            : settings.nonNotchHeight
    }
}

/// Frame of the screen with this UUID, or the main screen's frame.
@MainActor
func getScreenFrame(_ screenUUID: String? = nil) -> CGRect? {
    var screen = NSScreen.main
    if let screenUUID, let match = NSScreen.screen(withUUID: screenUUID) {
        screen = match
    }
    return screen?.frame
}

/// Closed notch size for the screen with this UUID (nil means the main screen).
@MainActor
func getClosedNotchSize(screenUUID: String? = nil) -> CGSize {
    var screen = NSScreen.main
    if let screenUUID, let match = NSScreen.screen(withUUID: screenUUID) {
        screen = match
    }
    guard let screen else {
        return CGSize(width: ClosedNotchSizing.fallbackWidth, height: 32)
    }
    return ClosedNotchSizing.size(for: ClosedNotchScreenMetrics(screen: screen), settings: .current)
}
