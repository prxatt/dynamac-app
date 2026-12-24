import Defaults
import SwiftUI

/// The rounded surface every settings row lives on.
struct SettingsCard<Content: View>: View {
    @Default(.dynamacGlassStyle) private var style
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14, content: content)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DynamacChrome.cardFill(for: style), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(DynamacChrome.cardStroke(for: style), lineWidth: 0.6))
            .toggleStyle(SettingsSwitchStyle())
    }
}
