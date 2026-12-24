import SwiftUI

/// Prominent cobalt button used for the main action of a card.
struct SettingsActionButton: View {
    let title: String
    var systemImage: String?
    var isProminent = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if let systemImage {
                Label(title, systemImage: systemImage).font(.system(size: 12, weight: .semibold))
            } else {
                Text(title).font(.system(size: 12, weight: .semibold))
            }
        }
        .modifier(SettingsButtonStyle(isProminent: isProminent))
    }
}

private struct SettingsButtonStyle: ViewModifier {
    let isProminent: Bool
    func body(content: Content) -> some View {
        if isProminent {
            content.buttonStyle(.borderedProminent).tint(DynamacPalette.cobalt).foregroundStyle(.white)
        } else {
            content.buttonStyle(.bordered).tint(.primary)
        }
    }
}
