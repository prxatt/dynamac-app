import Foundation

/// Pure editing rules for the five control slots of the Now Playing card.
enum MusicSlotLayout {
    static let slotCount = 5

    /// Always exactly `slotCount` entries: extra ones are cut, missing ones are empty.
    static func padded(_ slots: [MusicControlButton]) -> [MusicControlButton] {
        Array((slots + Array(repeating: .none, count: slotCount)).prefix(slotCount))
    }

    /// Puts `control` into `index`; if it already sat in another slot, that slot is emptied.
    static func placing(_ control: MusicControlButton, at index: Int, in slots: [MusicControlButton]) -> [MusicControlButton] {
        var result = padded(slots)
        guard result.indices.contains(index) else { return result }
        if control != .none {
            for position in result.indices where result[position] == control { result[position] = .none }
        }
        result[index] = control
        return result
    }

    static func swapping(_ first: Int, _ second: Int, in slots: [MusicControlButton]) -> [MusicControlButton] {
        var result = padded(slots)
        guard result.indices.contains(first), result.indices.contains(second) else { return result }
        result.swapAt(first, second)
        return result
    }

    static func clearing(_ index: Int, in slots: [MusicControlButton]) -> [MusicControlButton] {
        var result = padded(slots)
        guard result.indices.contains(index) else { return result }
        result[index] = .none
        return result
    }

    /// Slot a click on a palette item should fill: the first empty one, else the first slot.
    static func targetForQuickPlace(in slots: [MusicControlButton]) -> Int {
        padded(slots).firstIndex(of: .none) ?? 0
    }

    // MARK: Drag payloads

    enum Payload: Equatable {
        case control(MusicControlButton)
        case slot(Int)

        init?(_ text: String) {
            if text.hasPrefix("control:"), let control = MusicControlButton(rawValue: String(text.dropFirst(8))) {
                self = .control(control)
            } else if text.hasPrefix("slot:"), let index = Int(text.dropFirst(5)) {
                self = .slot(index)
            } else {
                return nil
            }
        }

        var text: String {
            switch self {
            case .control(let control): "control:\(control.rawValue)"
            case .slot(let index): "slot:\(index)"
            }
        }
    }
}
