import SwiftUI

/// A titled card with an optional footnote underneath.
struct SettingsGroup<Content: View>: View {
    let title: String
    var badge: String?
    var footer: String?
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsGroupTitle(title, badge: badge)
            SettingsCard(content: content)
            if let footer { SettingsFootnote(footer).padding(.horizontal, 4) }
        }
    }
}
