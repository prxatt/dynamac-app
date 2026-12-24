import Foundation

extension SneakContentType {
    /// True for the system-HUD kinds (volume, brightness, keyboard backlight, mic) that can
    /// stand in for the header controls while the notch is open.
    var isHUDClass: Bool {
        switch self {
        case .volume, .brightness, .backlight, .mic: true
        case .music, .battery, .download: false
        }
    }
}
