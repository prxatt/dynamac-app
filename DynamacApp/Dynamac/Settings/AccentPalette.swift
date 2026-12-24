import AppKit

/// The eight macOS accent colours, as sRGB.
enum AccentPalette {
    struct Preset: Identifiable {
        let name: String
        let red: CGFloat, green: CGFloat, blue: CGFloat
        var id: String { name }
        var nsColor: NSColor { NSColor(srgbRed: red, green: green, blue: blue, alpha: 1) }
    }

    static let presets: [Preset] = [
        .init(name: "Blue", red: 0.000, green: 0.478, blue: 1.000),
        .init(name: "Purple", red: 0.647, green: 0.314, blue: 0.655),
        .init(name: "Pink", red: 0.969, green: 0.310, blue: 0.620),
        .init(name: "Red", red: 1.000, green: 0.322, blue: 0.341),
        .init(name: "Orange", red: 0.969, green: 0.510, blue: 0.106),
        .init(name: "Yellow", red: 1.000, green: 0.776, blue: 0.000),
        .init(name: "Green", red: 0.384, green: 0.729, blue: 0.275),
        .init(name: "Graphite", red: 0.549, green: 0.549, blue: 0.549)
    ]

    /// Index of the preset within 0.01 of `color` on every channel.
    static func matchingPreset(for color: NSColor) -> Int? {
        guard let rgb = color.usingColorSpace(.sRGB) else { return nil }
        return presets.firstIndex {
            abs($0.red - rgb.redComponent) < 0.01 && abs($0.green - rgb.greenComponent) < 0.01 && abs($0.blue - rgb.blueComponent) < 0.01
        }
    }

    static func archive(_ color: NSColor) -> Data? {
        guard let rgb = color.usingColorSpace(.sRGB) else { return nil }
        return try? NSKeyedArchiver.archivedData(withRootObject: rgb, requiringSecureCoding: false)
    }

    /// An unreadable blob yields nil, which callers treat as the system accent.
    static func unarchive(_ data: Data?) -> NSColor? {
        guard let data else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data)
    }
}
