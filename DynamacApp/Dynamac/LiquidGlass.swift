//
//  LiquidGlass.swift
//  Dynamac — liquid glass chrome + solid dark mode + legible text tokens.
//

import SwiftUI
import Defaults
import AppKit

// MARK: - Style

/// User-selectable notch surface appearance.
enum DynamacGlassStyle: String, CaseIterable, Identifiable, Defaults.Serializable {
    case liquidLight = "Liquid Glass"
    case liquidDark = "Dark Liquid Glass"
    /// Opaque charcoal plate — no behind-window blur (highest contrast).
    case solidDark = "Dark Mode"

    var id: String { rawValue }

    var displayName: String { rawValue }

    var isLiquidGlass: Bool {
        switch self {
        case .liquidLight, .liquidDark: return true
        case .solidDark: return false
        }
    }

    var iconName: String {
        switch self {
        case .liquidLight: return "sun.max.fill"
        case .liquidDark: return "drop.fill"
        case .solidDark: return "moon.fill"
        }
    }

    var next: DynamacGlassStyle {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .liquidDark }
        return all[(idx + 1) % all.count]
    }
}

extension Defaults.Keys {
    static let dynamacGlassStyle = Key<DynamacGlassStyle>(
        "dynamacGlassStyle",
        default: .liquidDark
    )
}

// MARK: - Semantic labels (must stay legible on each surface)

/// High-contrast text and control colors keyed by notch glass style.
enum DynamacPalette {
    static let cobalt = Color(red: 6 / 255, green: 72 / 255, blue: 216 / 255)
    /// Small blue symbols and selection indicators on dark glass need a lighter ink.
    static let cobaltInkOnDark = Color(red: 145 / 255, green: 181 / 255, blue: 255 / 255)
    static let persimmon = Color(red: 255 / 255, green: 121 / 255, blue: 63 / 255)
    static let sunshine = Color(red: 255 / 255, green: 223 / 255, blue: 112 / 255)
    /// Live and charging green, the same #34D27B the website uses.
    static let live = Color(red: 52 / 255, green: 210 / 255, blue: 123 / 255)
}

enum DynamacChrome {
    static func primaryLabel(for style: DynamacGlassStyle = Defaults[.dynamacGlassStyle]) -> Color {
        switch style {
        case .liquidLight:
            // Dark ink on light glass — pure white is invisible.
            return Color(red: 0.07, green: 0.07, blue: 0.09)
        case .liquidDark, .solidDark:
            return Color.white
        }
    }

    static func secondaryLabel(for style: DynamacGlassStyle = Defaults[.dynamacGlassStyle]) -> Color {
        switch style {
        case .liquidLight:
            return Color(red: 0.22, green: 0.22, blue: 0.26).opacity(0.92)
        case .liquidDark:
            return Color.white.opacity(0.78)
        case .solidDark:
            return Color.white.opacity(0.72)
        }
    }

    static func tertiaryLabel(for style: DynamacGlassStyle = Defaults[.dynamacGlassStyle]) -> Color {
        switch style {
        case .liquidLight:
            return Color(red: 0.32, green: 0.32, blue: 0.36).opacity(0.88)
        case .liquidDark:
            return Color.white.opacity(0.58)
        case .solidDark:
            return Color.white.opacity(0.52)
        }
    }

    /// Unfilled timeline rail.
    static func trackBackground(for style: DynamacGlassStyle = Defaults[.dynamacGlassStyle]) -> Color {
        switch style {
        case .liquidLight:
            return Color.black.opacity(0.18)
        case .liquidDark:
            return Color.white.opacity(0.28)
        case .solidDark:
            return Color.white.opacity(0.22)
        }
    }

    /// Filled timeline when not using album / accent coloring.
    static func trackFill(for style: DynamacGlassStyle = Defaults[.dynamacGlassStyle]) -> Color {
        DynamacPalette.cobalt
    }

    static func controlIcon(for style: DynamacGlassStyle = Defaults[.dynamacGlassStyle]) -> Color {
        primaryLabel(for: style).opacity(0.92)
    }

    static func mutedControlIcon(for style: DynamacGlassStyle = Defaults[.dynamacGlassStyle]) -> Color {
        secondaryLabel(for: style).opacity(0.85)
    }

    /// Soft glass card (LIVE panel) fill sit on top of the surface.
    static func cardFill(for style: DynamacGlassStyle = Defaults[.dynamacGlassStyle]) -> LinearGradient {
        switch style {
        case .liquidLight:
            return LinearGradient(
                colors: [Color.white.opacity(0.55), Color.white.opacity(0.32)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .liquidDark:
            return LinearGradient(
                colors: [Color.white.opacity(0.12), Color.white.opacity(0.05)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .solidDark:
            return LinearGradient(
                colors: [Color.white.opacity(0.10), Color.white.opacity(0.04)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    static func cardStroke(for style: DynamacGlassStyle = Defaults[.dynamacGlassStyle]) -> Color {
        switch style {
        case .liquidLight: return Color.black.opacity(0.10)
        case .liquidDark: return Color.white.opacity(0.14)
        case .solidDark: return Color.white.opacity(0.12)
        }
    }

    /// Tab pill track behind Playing / Intent / Shelf — parity with web NotchTabPills.
    static func tabBarTrack(for style: DynamacGlassStyle = Defaults[.dynamacGlassStyle]) -> Color {
        switch style {
        case .liquidLight:
            return Color.white.opacity(0.38)
        case .liquidDark, .solidDark:
            return Color.white.opacity(0.08)
        }
    }

    // MARK: Widget chrome (Intent mode pills, focus controls — web glass-themes.ts)

    static func widgetInset(for style: DynamacGlassStyle = Defaults[.dynamacGlassStyle]) -> Color {
        switch style {
        case .liquidLight: return .white
        case .liquidDark: return Color.white.opacity(0.08)
        case .solidDark: return Color.white.opacity(0.06)
        }
    }

    static func widgetBorder(for style: DynamacGlassStyle = Defaults[.dynamacGlassStyle]) -> Color {
        switch style {
        case .liquidLight: return Color.black.opacity(0.08)
        case .liquidDark: return Color.white.opacity(0.12)
        case .solidDark: return Color.white.opacity(0.10)
        }
    }

    static func widgetText(for style: DynamacGlassStyle = Defaults[.dynamacGlassStyle]) -> Color {
        primaryLabel(for: style)
    }

    static func widgetMuted(for style: DynamacGlassStyle = Defaults[.dynamacGlassStyle]) -> Color {
        switch style {
        case .liquidLight:
            return Color(red: 0.30, green: 0.32, blue: 0.38)
        case .liquidDark:
            return Color.white.opacity(0.72)
        case .solidDark:
            return Color.white.opacity(0.65)
        }
    }
}

// MARK: - Tab accent colors (web TAB_ACCENTS)

enum DynamacTabAccent {
    case playing, intent, shelf

    static func forView(_ view: NotchViews) -> DynamacTabAccent {
        switch view {
        case .home: return .playing
        case .intent: return .intent
        case .shelf: return .shelf
        }
    }

    var fill: Color {
        DynamacPalette.cobalt
    }

    var activeText: Color {
        .white
    }

    var inactiveText: Color {
        DynamacChrome.widgetMuted()
    }
}

// MARK: - Theme cycle (bottom-right of open notch)

struct DynamacGlassStyleCycleButton: View {
    @Default(.dynamacGlassStyle) private var glassStyle

    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                glassStyle = glassStyle.next
            }
        } label: {
            Image(systemName: glassStyle.iconName)
                .font(.system(size: 6, weight: .regular))
                .foregroundStyle(DynamacChrome.widgetMuted(for: glassStyle).opacity(0.55))
                .frame(width: 11, height: 11)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Theme: \(glassStyle.displayName)")
        .help("Switch theme (\(glassStyle.displayName))")
    }
}

// MARK: - Glass / solid surface recipes

enum DynamacGlass {
    static func material(for style: DynamacGlassStyle) -> NSVisualEffectView.Material {
        switch style {
        case .liquidLight:
            return .hudWindow
        case .liquidDark:
            return .hudWindow
        case .solidDark:
            return .hudWindow // unused when not liquid
        }
    }

    static func preferredScheme(for style: DynamacGlassStyle) -> ColorScheme {
        switch style {
        case .liquidLight: return .light
        case .liquidDark, .solidDark: return .dark
        }
    }

    /// Grade so type stays legible; liquid modes still read wallpaper.
    static func tint(for style: DynamacGlassStyle) -> Color {
        switch style {
        case .liquidLight:
            // Stronger milk so dark ink always clears bright wallpaper.
            return Color.white.opacity(0.18)
        case .liquidDark:
            // Deeper charcoal veil so white labels clear light wallpaper.
            // Dark glass must remain dark over a white application/window.
            // The native clear material supplies refraction; this grade supplies
            // readable foreground contrast without a gray HUD frosting layer.
            return Color(red: 0.025, green: 0.05, blue: 0.10).opacity(0.70)
        case .solidDark:
            return Color.clear
        }
    }

    static func edgeStroke(for style: DynamacGlassStyle) -> LinearGradient {
        switch style {
        case .liquidLight:
            return LinearGradient(
                colors: [
                    Color.white.opacity(0.90),
                    Color.black.opacity(0.06),
                    Color.white.opacity(0.50)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .liquidDark:
            return LinearGradient(
                colors: [
                    Color.white.opacity(0.42),
                    Color.white.opacity(0.10),
                    Color.white.opacity(0.22)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .solidDark:
            return LinearGradient(
                colors: [
                    Color.white.opacity(0.14),
                    Color.white.opacity(0.04),
                    Color.white.opacity(0.08)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    static func specular(for style: DynamacGlassStyle) -> LinearGradient {
        switch style {
        case .liquidLight:
            return LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(0.55), location: 0),
                    .init(color: Color.white.opacity(0.12), location: 0.16),
                    .init(color: Color.clear, location: 0.40),
                    .init(color: Color.clear, location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .liquidDark:
            return LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(0.22), location: 0),
                    .init(color: Color.white.opacity(0.06), location: 0.14),
                    .init(color: Color.clear, location: 0.36),
                    .init(color: Color.clear, location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .solidDark:
            return LinearGradient(colors: [.clear, .clear], startPoint: .top, endPoint: .bottom)
        }
    }
}

/// Compatibility material that samples the desktop behind the window.
struct BehindWindowGlass: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var emphasized: Bool = true

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = emphasized
        view.wantsLayer = true
        view.layer?.masksToBounds = true
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = emphasized
    }
}

/// Native AppKit glass samples across the borderless panel's window boundary.
/// SwiftUI's in-window glass over an NSVisualEffectView doubled the frosting.
@available(macOS 26.0, *)
struct NativeNotchGlass: NSViewRepresentable {
    var style: DynamacGlassStyle
    var cornerRadius: CGFloat

    func makeNSView(context: Context) -> NSGlassEffectView {
        let view = NSGlassEffectView()
        configure(view)
        return view
    }

    func updateNSView(_ view: NSGlassEffectView, context: Context) { configure(view) }

    private func configure(_ view: NSGlassEffectView) {
        view.style = .clear
        view.cornerRadius = cornerRadius
        view.appearance = NSAppearance(named: style == .liquidLight ? .aqua : .darkAqua)
        view.tintColor = style == .liquidLight
            ? NSColor.white.withAlphaComponent(0.12)
            : NSColor(red: 0.06, green: 0.11, blue: 0.19, alpha: 0.22)
    }
}

/// Notch chrome fill — liquid glass over the desktop, or solid dark plate.
struct DynamacGlassBackground: View {
    var style: DynamacGlassStyle = Defaults[.dynamacGlassStyle]
    var cornerRadius: CGFloat = 0
    /// Off when the caller outlines its own silhouette, so two different outlines never fight.
    var drawsEdge = true
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private var useGlass: Bool { style.isLiquidGlass && !reduceTransparency && contrast != .increased }

    var body: some View {
        ZStack {
            if useGlass {
                if #available(macOS 26.0, *) {
                    NativeNotchGlass(style: style, cornerRadius: cornerRadius)
                        .allowsHitTesting(false)
                } else {
                    BehindWindowGlass(material: DynamacGlass.material(for: style))
                        .allowsHitTesting(false)
                }
            } else {
                // Solid dark mode — opaque charcoal, no desktop bleed.
                (style == .liquidLight ? Color(red: 0.94, green: 0.96, blue: 0.99) : Color(red: 0.06, green: 0.07, blue: 0.10))
                    .allowsHitTesting(false)
            }

            DynamacGlass.tint(for: style)
                .allowsHitTesting(false)

            if useGlass {
                DynamacGlass.specular(for: style)
                    .blendMode(.screen)
                    .opacity(style == .liquidLight ? 0.55 : 0.50)
                    .allowsHitTesting(false)
            }

            if useGlass {
                VStack(spacing: 0) {
                    LinearGradient(
                        colors: [
                            Color.white.opacity(style == .liquidLight ? 0.50 : 0.28),
                            Color.clear
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 1)
                    Spacer(minLength: 0)
                }
                .allowsHitTesting(false)
            }
        }
        .overlay {
            if !drawsEdge {
                EmptyView()
            } else if cornerRadius > 0 {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(DynamacGlass.edgeStroke(for: style), lineWidth: style.isLiquidGlass ? 0.8 : 0.6)
                    .blendMode(style.isLiquidGlass ? .screen : .normal)
                    .allowsHitTesting(false)
            } else {
                Rectangle()
                    .strokeBorder(DynamacGlass.edgeStroke(for: style), lineWidth: 0.55)
                    .blendMode(style.isLiquidGlass ? .screen : .normal)
                    .opacity(style.isLiquidGlass ? 0.8 : 1)
                    .allowsHitTesting(false)
            }
        }
        .preferredColorScheme(DynamacGlass.preferredScheme(for: style))
    }
}

extension View {
    func dynamacGlassSurface(
        style: DynamacGlassStyle = Defaults[.dynamacGlassStyle],
        cornerRadius: CGFloat = 0
    ) -> some View {
        background {
            DynamacGlassBackground(style: style, cornerRadius: cornerRadius)
        }
    }
}
