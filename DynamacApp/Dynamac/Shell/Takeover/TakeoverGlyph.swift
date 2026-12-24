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
