//
//  NotchEnums.swift
//  Dynamac — small enums shared across the notch shell.
//
//  Raw strings of the Defaults-backed enums are persisted in user settings:
//  never change them.
//

import Defaults
import Foundation

/// Presentation family used by the animation presets.
enum Style {
    case notch
    case floating
}

enum ContentType: Int, Codable {
    case normal
    case menu
    case settings
}

enum NotchState {
    case closed
    case open
}

enum NotchViews: Hashable {
    case home
    case intent
    case shelf
}

enum DownloadIndicatorStyle: String, Defaults.Serializable {
    case progress = "Progress"
    case percentage = "Percentage"
}

enum DownloadIconStyle: String, Defaults.Serializable {
    case onlyAppIcon = "Only app icon"
    case onlyIcon = "Only download icon"
    case iconAndAppIcon = "Icon and app icon"
}

/// How the collapsed notch shows a meeting in progress.
enum MeetingProgressStyle: String, Defaults.Serializable, CaseIterable {
    case ring = "Progress ring"
    case timeLeft = "Time left"
}

enum MirrorShapeEnum: String, Defaults.Serializable {
    case rectangle = "Rectangular"
    case circle = "Circular"
}

enum WindowHeightMode: String, Defaults.Serializable {
    case matchMenuBar = "Match menubar height"
    case matchRealNotchSize = "Match real notch height"
    case custom = "Custom height"
}

enum SliderColorEnum: String, CaseIterable, Defaults.Serializable {
    case white = "White"
    case albumArt = "Match album art"
    case accent = "Accent color"
}
