//
//  IntentPalette.swift
//  Bauhaus Intent colors — parity with dynamac-web intent-plan-data.ts (2fd22b9)
//

import AppKit
import SwiftUI

enum IntentPalette {
    static let ink = Color(red: 26 / 255, green: 26 / 255, blue: 24 / 255)
    static let inkMuted = Color(red: 26 / 255, green: 26 / 255, blue: 24 / 255).opacity(0.62)
    static let todayFill = DynamacPalette.persimmon
    static let calendarFill = todayFill
    static let frameOutline = Color(red: 26 / 255, green: 26 / 255, blue: 24 / 255).opacity(0.22)
    static let addButton = Color(red: 224 / 255, green: 79 / 255, blue: 61 / 255)
    static let completedToggleActive = ink
    static let completedToggleIdle = todayFill

    static let cursorOrbBlue = Color(red: 72 / 255, green: 168 / 255, blue: 250 / 255) // #48a8fa
    static let claudeOrbOrange = Color(red: 245 / 255, green: 133 / 255, blue: 46 / 255) // #f5852e

    // Focus column — distinct from Today/Calendar orange so the two cards never match
    static let focusPrimary = Color.white
    static let focusMuted = Color.white.opacity(0.62)
    static let focusTrack = Color.white.opacity(0.22)
    static let focusInset = Color.white.opacity(0.14)
    static let focusIdleFill = DynamacPalette.cobalt
    static let focusIdleAlt = Color(red: 58 / 255, green: 46 / 255, blue: 92 / 255) // deep violet fallback
    static let focusBlockLit = DynamacPalette.sunshine
    static let focusToggleOn = cursorOrbBlue
    static let breakGreen = Color(red: 74 / 255, green: 158 / 255, blue: 50 / 255)
    /// Break grid — soft mint lit cells on a deeper calm green track.
    static let breakBlockLit = Color(red: 210 / 255, green: 245 / 255, blue: 175 / 255)
    static let breakBlockMuted = Color(red: 28 / 255, green: 72 / 255, blue: 36 / 255).opacity(0.45)
    static let breakCardFill = Color(red: 24 / 255, green: 78 / 255, blue: 70 / 255)
    static let focusEnd = addButton

    /// Card fill that stays visually distinct from the Intent panel orange.
    static func focusCardFill(
        phase: IntentFocusPhase,
        category: IntentTaskCategory,
        custom: [String: IntentCustomCategory] = [:]
    ) -> Color {
        switch phase {
        case .break:
            return breakCardFill
        case .idle:
            return focusIdleFill
        case .work:
            let preferred = categoryColor(category, custom: custom)
            if colorsTooClose(preferred, todayFill) || colorsTooClose(preferred, calendarFill) {
                return focusIdleAlt
            }
            return preferred
        }
    }

    private static func colorsTooClose(_ a: Color, _ b: Color) -> Bool {
        let ra = rgba(a), rb = rgba(b)
        let dr = ra.r - rb.r, dg = ra.g - rb.g, db = ra.b - rb.b
        return (dr * dr + dg * dg + db * db) < 0.12
    }

    private static func rgba(_ color: Color) -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        #if canImport(AppKit)
        let ns = NSColor(color)
        guard let converted = ns.usingColorSpace(.sRGB) else { return (0, 0, 0, 1) }
        return (converted.redComponent, converted.greenComponent, converted.blueComponent, converted.alphaComponent)
        #else
        return (0, 0, 0, 1)
        #endif
    }

    private static let monthColors: [String: String] = [
        "JAN": "#5b7fd4", "FEB": "#e85d75", "MAR": "#4a9e32", "APR": "#f5c842",
        "MAY": "#9b59b6", "JUN": "#00a8a8", "JUL": "#e04f3d", "AUG": "#ff8c42",
        "SEP": "#f0a030", "OCT": "#8b5a2b", "NOV": "#6b4c9a", "DEC": "#2e5aac",
    ]

    static func monthBarColor(_ monthLabel: String) -> Color {
        Color(intentHex: monthColors[monthLabel] ?? "#c8c4bc")
    }

    static func categoryColor(_ category: IntentTaskCategory, custom: [String: IntentCustomCategory] = [:]) -> Color {
        if let builtIn = category.builtIn {
            switch builtIn {
            case .work: return Color(red: 43 / 255, green: 94 / 255, blue: 168 / 255)      // #2b5ea8
            case .personal: return Color(red: 212 / 255, green: 85 / 255, blue: 106 / 255) // #d4556a
            case .hobby: return Color(red: 123 / 255, green: 79 / 255, blue: 212 / 255)    // #7b4fd4
            case .activity: return Color(red: 61 / 255, green: 170 / 255, blue: 61 / 255)  // #3daa3d
            case .holiday: return Color(red: 122 / 255, green: 45 / 255, blue: 36 / 255)   // wine — never Work blue
            case .birthday: return Color(red: 180 / 255, green: 83 / 255, blue: 9 / 255)  // amber — never task hues
            }
        }
        if let custom = custom[category.rawValue] {
            return Color(intentHex: custom.colorHex)
        }
        return Color(red: 92 / 255, green: 94 / 255, blue: 90 / 255)
    }

    static func categoryLabel(_ category: IntentTaskCategory, custom: [String: IntentCustomCategory] = [:]) -> String {
        if let builtIn = category.builtIn {
            return builtIn.label
        }
        return custom[category.rawValue]?.label ?? "Custom"
    }
}

/// Scroll area fills the orange Intent panel (parent sets height).
enum IntentListMetrics {
    static let listMinHeight: CGFloat = 148
}

extension Color {
    init(intentHex: String) {
        let hex = intentHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r, g, b: Double
        switch hex.count {
        case 6:
            r = Double((int >> 16) & 0xFF) / 255
            g = Double((int >> 8) & 0xFF) / 255
            b = Double(int & 0xFF) / 255
        default:
            r = 0; g = 0; b = 0
        }
        self.init(red: r, green: g, blue: b)
    }
}
