import SwiftUI

/// One look for every place a value is typed inside the notch: a dark, opaque field with white text, a soft
/// placeholder and a sunshine ring while focused. It matches the dark pills and buttons on the orange cards, so
/// a field reads as part of the card instead of a white hole in it, and typed text never loses contrast.
enum NotchInput {
    static let fill = Color(red: 0.105, green: 0.088, blue: 0.075)
    static let text = Color.white
    static let placeholder = Color.white.opacity(0.52)
    static let stroke = Color.white.opacity(0.08)
    static let focus = DynamacPalette.sunshine
}

private struct NotchInputFieldModifier: ViewModifier {
    var focused: Bool
    var cornerRadius: CGFloat
    var horizontalPadding: CGFloat
    var verticalPadding: CGFloat

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .foregroundStyle(NotchInput.text)
            .tint(NotchInput.focus)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .background(NotchInput.fill, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(focused ? NotchInput.focus : NotchInput.stroke, lineWidth: focused ? 1.6 : 0.75)
            )
            .environment(\.colorScheme, .dark)
            .animation(.easeOut(duration: 0.15), value: focused)
    }
}

extension View {
    func notchInputField(focused: Bool = false, cornerRadius: CGFloat = 8,
                         horizontalPadding: CGFloat = 10, verticalPadding: CGFloat = 4) -> some View {
        modifier(NotchInputFieldModifier(focused: focused, cornerRadius: cornerRadius,
                                         horizontalPadding: horizontalPadding, verticalPadding: verticalPadding))
    }
}

extension NotchInput {
    /// Placeholder text for a notch input, readable on the light field.
    static func prompt(_ text: String) -> Text {
        Text(text).foregroundStyle(placeholder)
    }
}
