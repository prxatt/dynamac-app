import SwiftUI

/// Icon, title and wording rules shared by the three HUD presentations.
enum HUDPresentation {
    enum SpeakerTiers { case lowMidHigh, thirds }

    static func title(for type: SneakContentType) -> String {
        switch type {
        case .volume: "Volume"
        case .brightness: "Brightness"
        case .backlight: "Backlight"
        case .mic: "Mic"
        default: ""
        }
    }

    static func symbol(for type: SneakContentType, value: CGFloat, override: String = "", tiers: SpeakerTiers = .lowMidHigh) -> String {
        if !override.isEmpty { return override }
        switch type {
        case .volume:
            if value <= 0 { return "speaker.slash.fill" }
            let (low, mid) = tiers == .thirds ? (1.0 / 3.0, 2.0 / 3.0) : (0.3, 0.8)
            if value <= low { return "speaker.wave.1.fill" }
            return value <= mid ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
        case .brightness:
            return value < 0.6 ? "sun.min.fill" : "sun.max.fill"
        case .backlight:
            return value < 0.5 ? "light.min" : "light.max"
        case .mic:
            return value <= 0 ? "mic.slash.fill" : "mic.fill"
        default:
            return "questionmark"
        }
    }

    /// Overridden icons are dimmed when the level is empty.
    static func iconOpacity(override: String, value: CGFloat) -> Double {
        !override.isEmpty && value <= 0 ? 0.55 : 1
    }

    static func percentText(type: SneakContentType, value: CGFloat) -> String {
        if type == .volume && value <= 0 { return "muted" }
        return "\(Int((min(max(value, 0), 1) * 100).rounded()))%"
    }

    static func micText(value: CGFloat, short: Bool = false) -> String {
        let muted = value <= 0
        if short { return muted ? "Muted" : "Unmuted" }
        return muted ? "Mic muted" : "Mic unmuted"
    }

    /// Pushes a dragged level to the real control. Backlight is display-only.
    @MainActor static func commit(type: SneakContentType, value: CGFloat, includeBacklight: Bool = false) {
        let level = Float(min(max(value, 0), 1))
        switch type {
        case .volume: VolumeManager.shared.setAbsolute(level)
        case .brightness: BrightnessManager.shared.setAbsolute(value: level)
        case .backlight where includeBacklight: KeyboardBacklightManager.shared.setAbsolute(value: level)
        default: break
        }
    }
}
