import SwiftUI

/// One line under the collapsed notch when an agent needs you or has finished, in the same place a song appears.
struct AgentPeekRow: View {
    let text: String
    let kind: ClosedStatusPolicy.AgentKind

    private var symbol: (name: String, color: Color) {
        switch kind {
        case .needsYou: ("exclamationmark.circle.fill", DynamacPalette.sunshine)
        case .resultReady: ("checkmark.circle.fill", Color(red: 0.55, green: 0.92, blue: 0.7))
        case .working: ("circle.dotted", .white.opacity(0.8))
        }
    }

    @State private var arrived = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(symbol.color)
                .symbolEffect(.bounce, options: .nonRepeating, isActive: arrived && !reduceMotion)
            Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                .lineLimit(1).truncationMode(.tail)
        }
        .frame(width: 240, alignment: .center)
        .onAppear { arrived = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}
