import Foundation

/// A system media key the app can take over.
enum MediaKey: Equatable {
    case volumeUp, volumeDown, mute
    case brightnessUp, brightnessDown
    case backlightUp, backlightDown

    /// Maps the HID auxiliary key code carried by a system-defined event.
    init?(code: Int) {
        switch code {
        case 0: self = .volumeUp
        case 1: self = .volumeDown
        case 7: self = .mute
        case 2: self = .brightnessUp
        case 3: self = .brightnessDown
        case 21: self = .backlightUp
        case 22: self = .backlightDown
        default: return nil
        }
    }
}

enum MediaKeyTarget: Equatable {
    case volume, brightness, backlight
}

enum MediaKeySettingsPane: Equatable {
    case sound, displays, keyboard

    var url: URL? {
        switch self {
        case .sound: URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension")
        case .displays: URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension")
        case .keyboard: URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")
        }
    }
}

/// What the interceptor should do with a decoded key press.
enum MediaKeyAction: Equatable {
    case adjust(MediaKeyTarget, direction: Float, divisor: Float)
    case toggleMute
    case openSettings(MediaKeySettingsPane)
    case showHUD(MediaKeyTarget)
    case swallowOnly
}

struct MediaKeyModifiers: Equatable {
    var option = false
    var shift = false
    var command = false
}

enum MediaKeyDecoder {
    /// Splits the packed `data1` of a system-defined event. Returns nil for key-up or unknown keys.
    static func keyDown(data1: Int) -> MediaKey? {
        let code = (data1 & 0xFFFF_0000) >> 16
        let state = (data1 & 0x0000_FF00) >> 8
        guard state == 0xA else { return nil }
        return MediaKey(code: code)
    }

    static func action(for key: MediaKey, modifiers: MediaKeyModifiers, optionKeyAction: OptionKeyAction) -> MediaKeyAction {
        let target = target(for: key, command: modifiers.command)

        if modifiers.option && !modifiers.shift {
            switch optionKeyAction {
            case .openSettings:
                switch target {
                case .volume: return .openSettings(.sound)
                case .brightness: return .openSettings(.displays)
                case .backlight: return .openSettings(.keyboard)
                }
            case .showHUD: return .showHUD(target)
            case .none: return .swallowOnly
            }
        }

        let divisor: Float = (modifiers.option && modifiers.shift) ? 4 : 1
        switch key {
        case .mute: return .toggleMute
        case .volumeUp, .brightnessUp, .backlightUp: return .adjust(target, direction: 1, divisor: divisor)
        case .volumeDown, .brightnessDown, .backlightDown: return .adjust(target, direction: -1, divisor: divisor)
        }
    }

    static func target(for key: MediaKey, command: Bool) -> MediaKeyTarget {
        switch key {
        case .volumeUp, .volumeDown, .mute: .volume
        case .brightnessUp, .brightnessDown: command ? .backlight : .brightness
        case .backlightUp, .backlightDown: .backlight
        }
    }
}
