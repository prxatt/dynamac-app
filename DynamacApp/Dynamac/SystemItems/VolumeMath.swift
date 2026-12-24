import Foundation

/// Pure arithmetic for key-driven volume and brightness steps.
enum SystemLevelMath {
    /// One key press moves the level by this fraction of the full range.
    static let baseStep: Float = 1.0 / 16.0
    static let minimumDivisor: Float = 0.25

    static func step(divisor: Float) -> Float {
        baseStep / max(divisor, minimumDivisor)
    }

    static func clamp(_ value: Float) -> Float {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }

    static func stepped(from current: Float, direction: Float, divisor: Float) -> Float {
        clamp(current + direction * step(divisor: divisor))
    }
}
