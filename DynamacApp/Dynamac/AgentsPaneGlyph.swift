import SwiftUI

/// "Fold the agents panel away": a small glass disc with an arrow driving into an edge. The panel lives on the
/// right of the card and folds into the orbs beside Settings, so the arrow points right, to the edge.
/// Hover brightens the disc and nudges the arrow; a press dips it. Quiet at rest, clear on approach.
struct AgentsPaneButton: View {
    let action: () -> Void
    @State private var hovering = false
    @State private var nudge = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.right.to.line.compact")
                .font(.system(size: 11, weight: .semibold))
                .symbolEffect(.bounce.up.byLayer, options: .nonRepeating, value: nudge)
                .offset(x: hovering && !reduceMotion ? 1.5 : 0)
                .foregroundStyle(.primary.opacity(hovering ? 1 : 0.72))
                .frame(width: 26, height: 26)
                .background {
                    Circle().fill(.primary.opacity(hovering ? 0.16 : 0.07))
                }
                .overlay {
                    Circle().strokeBorder(
                        LinearGradient(colors: [.white.opacity(scheme == .dark ? 0.34 : 0.7), .white.opacity(0.04)],
                                       startPoint: .top, endPoint: .bottom),
                        lineWidth: 0.7)
                }
                .shadow(color: .black.opacity(hovering ? 0.28 : 0.14), radius: hovering ? 5 : 2.5, y: hovering ? 2 : 1)
                .scaleEffect(hovering && !reduceMotion ? 1.07 : 1)
                .contentShape(Circle())
        }
        .buttonStyle(DynamacPressStyle(scale: 0.9))
        .onHover { inside in
            withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.72)) { hovering = inside }
            if inside { nudge += 1 }
        }
        .accessibilityLabel("Fold agents away")
        .help("Fold the agents into orbs beside Settings. Click an orb to bring them back.")
    }
}
