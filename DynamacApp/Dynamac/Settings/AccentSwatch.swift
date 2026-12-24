import SwiftUI

/// Round colour chip used for accent presets.
struct AccentSwatch: View {
    let name: String
    let color: Color
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle().fill(color)
                .frame(width: 24, height: 24)
                .overlay(Circle().strokeBorder(.primary.opacity(0.25), lineWidth: 0.6))
                .overlay { if isSelected { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white).shadow(radius: 1) } }
                .padding(3)
                .overlay(Circle().strokeBorder(isSelected ? Color.primary : .clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help(name)
    }
}
