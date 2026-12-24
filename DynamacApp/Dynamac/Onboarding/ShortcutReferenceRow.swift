import Defaults
import SwiftUI

/// A key combination chip next to what it does.
struct ShortcutReferenceRow: View {
    let keys: String
    let action: String
    @Default(.dynamacGlassStyle) private var style

    var body: some View {
        HStack(spacing: 10) {
            Text(keys)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(DynamacChrome.cardFill(for: style), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(DynamacChrome.cardStroke(for: style), lineWidth: 0.6))
            Text(action)
                .font(.system(size: 13))
                .foregroundStyle(DynamacChrome.secondaryLabel(for: style))
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
