import Defaults
import Foundation

/// One assignable slot in the transport row. Raw values are persisted in
/// `Defaults[.musicControlSlots]`, so the case names must never change.
enum MusicControlButton: String, CaseIterable, Identifiable, Codable, Defaults.Serializable {
    case shuffle, previous, playPause, next, repeatMode, volume, favorite, goBackward, goForward, none

    var id: String { rawValue }

    static let defaultLayout: [MusicControlButton] = [.none, .previous, .playPause, .next, .none]
    static let minSlotCount = 3
    static let maxSlotCount = 5

    /// What the user may choose from; an empty slot is not a choice.
    static let pickerOptions: [MusicControlButton] = [
        .shuffle, .previous, .playPause, .next, .repeatMode, .favorite, .volume, .goBackward, .goForward
    ]

    var label: String {
        switch self {
        case .shuffle: "Shuffle"
        case .previous: "Previous"
        case .playPause: "Play/Pause"
        case .next: "Next"
        case .repeatMode: "Repeat"
        case .volume: "Volume"
        case .favorite: "Favorite"
        case .goBackward: "Backward 15s"
        case .goForward: "Forward 15s"
        case .none: "Empty slot"
        }
    }

    var iconName: String {
        switch self {
        case .shuffle: "shuffle"
        case .previous: "backward.fill"
        case .playPause: "playpause"
        case .next: "forward.fill"
        case .repeatMode: "repeat"
        case .volume: "speaker.wave.2.fill"
        case .favorite: "heart"
        case .goBackward: "gobackward.15"
        case .goForward: "goforward.15"
        case .none: ""
        }
    }

    var prefersLargeScale: Bool { self == .playPause }
}
