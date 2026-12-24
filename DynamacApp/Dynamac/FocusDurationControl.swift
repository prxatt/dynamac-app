import Foundation

/// One consistent scale for buttons, scrubbing and keyboard adjustment.
enum FocusDurationControl {
    static let minimum = 5
    static let maximum = 240
    static let step = 5
    static func clamped(_ minutes: Int) -> Int {
        let bounded = min(maximum, max(minimum, minutes))
        return Int((Double(bounded) / Double(step)).rounded()) * step
    }
    static func scrubbed(from minutes: Int, translation: Double) -> Int {
        guard translation.isFinite else { return clamped(minutes) }
        let steps = (min(600, max(-600, translation)) / 12).rounded()
        return clamped(minutes + Int(steps) * step)
    }
}
