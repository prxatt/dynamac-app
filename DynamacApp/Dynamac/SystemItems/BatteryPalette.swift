import SwiftUI

/// Pure colour and text rules for the battery glyph.
enum BatteryPalette {
    static func fillColor(level: Float, isCharging: Bool, isPluggedIn: Bool, isLowPower: Bool) -> Color {
        if isLowPower { return .yellow }
        if level <= 20 && !isCharging && !isPluggedIn { return .red }
        if isCharging || isPluggedIn || level >= 100 { return .green }
        return .primary
    }

    static func fillFraction(level: Float) -> CGFloat {
        CGFloat(min(max(level, 0), 100) / 100)
    }

    static func percentText(level: Float) -> String {
        "\(Int(min(max(level, 0), 100).rounded()))%"
    }
}
