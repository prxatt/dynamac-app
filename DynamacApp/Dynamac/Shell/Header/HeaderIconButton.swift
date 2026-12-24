import SwiftUI

/// A 26 pt round glyph button used for the open notch's trailing controls.
struct HeaderIconButton: View {
    let systemName: String
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary.opacity(0.9))
                .frame(width: 26, height: 26)
                .background(Circle().fill(.primary.opacity(0.10)))
                .overlay(Circle().strokeBorder(.primary.opacity(0.16), lineWidth: 0.5))
                .contentShape(Circle())
        }
        .buttonStyle(DynamacPressStyle(scale: 0.95))
        .help(label)
        .accessibilityLabel(label)
    }
}
