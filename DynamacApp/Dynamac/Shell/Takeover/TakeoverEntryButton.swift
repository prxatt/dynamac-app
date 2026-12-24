import SwiftUI

/// Bottom-right of Now Playing: opens the full-screen takeover.
struct TakeoverEntryButton: View {
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button { TakeoverController.shared.present() } label: {
            TakeoverGlyph(hovering: hovering)
                .frame(width: 14, height: 14)
                .frame(width: 28, height: 28)
                .background(Circle().fill(.primary.opacity(hovering ? 0.14 : 0.07)))
                .contentShape(Circle())
        }
        .buttonStyle(DynamacPressStyle(scale: 0.9))
        .onHover { inside in withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { hovering = inside } }
        .accessibilityLabel("Full screen Now Playing")
        .help("Full screen. Press Esc to come back.")
    }
}
