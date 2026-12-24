//
//  ShellSettingEnums.swift
//  Dynamac — raw-string setting enums. The raw values are persisted: do not change them.
//

import Defaults
import Foundation

extension Notification.Name {
    static let mediaControllerChanged = Notification.Name("mediaControllerChanged")
}

/// When the closed notch hides because the screen is full-screen.
enum HideNotchOption: String, Defaults.Serializable {
    case always
    case nowPlayingOnly
    case never
}

enum MediaControllerType: String, CaseIterable, Identifiable, Defaults.Serializable {
    case nowPlaying = "Now Playing"
    case appleMusic = "Apple Music"
    case spotify = "Spotify"
    case youtubeMusic = "YouTube Music"

    var id: String { rawValue }
}

enum SneakPeekStyle: String, CaseIterable, Identifiable, Defaults.Serializable {
    case standard = "Default"
    case inline = "Inline"

    var id: String { rawValue }
}

enum OptionKeyAction: String, CaseIterable, Identifiable, Defaults.Serializable {
    case openSettings = "Open System Settings"
    case showHUD = "Show HUD"
    case none = "No Action"

    var id: String { rawValue }
}
