import SwiftUI

/// Four drawn corners. Expanding, they point outward; closing, inward. On hover they ease apart (or together) a
/// little, previewing the motion. A Shape, so the ease is animated by SwiftUI.
struct TakeoverCorners: Shape {
    var closing = false
    var spread: CGFloat = 0

    var animatableData: CGFloat {
        get { spread }
        set { spread = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let arm = min(rect.width, rect.height) * 0.30
        let inset = 1 + (closing ? 3.4 : 0) + (closing ? spread * 0.9 : -spread * 1.3)
        var path = Path()
        for (point, dx, dy) in [
            (CGPoint(x: rect.minX + inset, y: rect.minY + inset), CGFloat(1), CGFloat(1)),
            (CGPoint(x: rect.maxX - inset, y: rect.minY + inset), -1, 1),
            (CGPoint(x: rect.minX + inset, y: rect.maxY - inset), 1, -1),
            (CGPoint(x: rect.maxX - inset, y: rect.maxY - inset), -1, -1),
        ] {
            path.move(to: CGPoint(x: point.x + dx * arm, y: point.y))
            path.addLine(to: point)
            path.addLine(to: CGPoint(x: point.x, y: point.y + dy * arm))
        }
        return path
    }
}

struct TakeoverGlyph: View {
    var closing = false
    var hovering = false

    var body: some View {
        TakeoverCorners(closing: closing, spread: hovering ? 1 : 0)
            .stroke(.primary, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: hovering)
            .accessibilityHidden(true)
    }
}

/// The glass circle button that carries a glyph or symbol on the takeover.
struct TakeoverIconButton<Icon: View>: View {
    let label: String
    var isOn = false
    let action: () -> Void
    @ViewBuilder var icon: (Bool) -> Icon
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            icon(hovering)
                .frame(width: 18, height: 18)
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .background(Circle().fill(.white.opacity(isOn ? 0.30 : (hovering ? 0.20 : 0.12))))
                .overlay(Circle().strokeBorder(.white.opacity(isOn ? 0.5 : 0.2), lineWidth: 0.7))
                .contentShape(Circle())
        }
        .buttonStyle(DynamacPressStyle(scale: 0.92))
        .onHover { inside in withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { hovering = inside } }
        .accessibilityLabel(label)
        .help(label)
    }
}


/// "Back to the notch": a small screen with its notch at the top. An arrow rises toward the notch and, on hover,
/// tucks into it as the notch fills, which is what the button does. Shown as a capsule with the Esc key beside it.
struct TakeoverNotchButton: View {
    let action: () -> Void
    @State private var hovering = false
    @State private var nudge = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                NotchTuck(progress: hovering ? 1 : 0)
                    .frame(width: 22, height: 17)
                Text("esc")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(hovering ? 0.95 : 0.7))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(.white.opacity(hovering ? 0.22 : 0.12)))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(.white.opacity(0.22), lineWidth: 0.6))
            }
            .foregroundStyle(.white)
            .padding(.leading, 14).padding(.trailing, 10)
            .frame(height: 42)
            .background {
                Capsule().fill(.ultraThinMaterial).environment(\.colorScheme, .dark)
                    .overlay(Capsule().fill(.white.opacity(hovering ? 0.16 : 0.07)))
            }
            .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(hovering ? 0.55 : 0.38), .white.opacity(0.06)],
                                                          startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
            .shadow(color: .black.opacity(hovering ? 0.32 : 0.2), radius: hovering ? 8 : 4, y: hovering ? 3 : 1.5)
            .scaleEffect(hovering && !reduceMotion ? 1.04 : 1)
            .contentShape(Capsule())
        }
        .buttonStyle(DynamacPressStyle(scale: 0.94))
        .onHover { inside in
            withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.72)) { hovering = inside }
        }
        .accessibilityLabel("Back to the notch")
        .accessibilityHint("Closes the full screen view. Escape does the same.")
        .help("Back to the notch (Esc)")
    }
}

/// A screen outline with a notch tab and an arrow pointing up into it. `progress` 1 moves the arrow into the notch
/// and fills it.
struct NotchTuck: View, Animatable {
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let line: CGFloat = 1.4
            let frame = CGRect(x: line / 2, y: line / 2, width: size.width - line, height: size.height - line)
            let outline = Path(roundedRect: frame, cornerRadius: 4.2, style: .continuous)
            context.stroke(outline, with: .color(.white.opacity(0.92)), lineWidth: line)

            // The notch hangs from the top edge, centred.
            let tabW: CGFloat = 8.5, tabH: CGFloat = 4.4
            let tab = CGRect(x: frame.midX - tabW / 2, y: frame.minY, width: tabW, height: tabH)
            var tabPath = Path()
            tabPath.move(to: CGPoint(x: tab.minX, y: tab.minY))
            tabPath.addLine(to: CGPoint(x: tab.maxX, y: tab.minY))
            tabPath.addLine(to: CGPoint(x: tab.maxX, y: tab.maxY - 1.8))
            tabPath.addQuadCurve(to: CGPoint(x: tab.maxX - 1.8, y: tab.maxY), control: CGPoint(x: tab.maxX, y: tab.maxY))
            tabPath.addLine(to: CGPoint(x: tab.minX + 1.8, y: tab.maxY))
            tabPath.addQuadCurve(to: CGPoint(x: tab.minX, y: tab.maxY - 1.8), control: CGPoint(x: tab.minX, y: tab.maxY))
            tabPath.closeSubpath()
            context.fill(tabPath, with: .color(.white.opacity(0.35 + 0.65 * progress)))

            // Arrow: from the middle of the screen, rising into the notch as progress grows.
            let rest = frame.midY - 1.2, tucked = tab.maxY + 2.0
            let tipY = rest + (tucked - rest) * progress
            let cx = frame.midX
            var arrow = Path()
            arrow.move(to: CGPoint(x: cx - 3.2, y: tipY + 3.2))
            arrow.addLine(to: CGPoint(x: cx, y: tipY))
            arrow.addLine(to: CGPoint(x: cx + 3.2, y: tipY + 3.2))
            arrow.move(to: CGPoint(x: cx, y: tipY))
            arrow.addLine(to: CGPoint(x: cx, y: tipY + 6.0))
            context.stroke(arrow, with: .color(.white), style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}
