//
//  SneakPeekTypes.swift
//  Dynamac — value types describing the transient HUD states of the notch.
//

import CoreGraphics
import Foundation

enum SneakContentType: String {
    case brightness
    case volume
    case backlight
    case music
    case mic
    case battery
    case download
}

/// State of the small transient HUD shown under (or inside) the notch.
struct SneakPeekState {
    var show = false
    var type: SneakContentType = .music
    var value: CGFloat = 0
    var icon = ""
}

/// Wire format for HUD events posted by other processes.
struct SharedSneakPeek: Codable {
    var show: Bool
    var type: String
    var value: String
    var icon: String
}

enum BrowserType {
    case chromium
    case safari
}

/// State of the expanding live-activity view (music, battery, downloads).
struct ExpandedItem {
    var show = false
    var type: SneakContentType = .battery
    var value: CGFloat = 0
    var browser: BrowserType = .chromium
}
