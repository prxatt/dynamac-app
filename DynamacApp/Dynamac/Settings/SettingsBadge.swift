import SwiftUI

/// Small neutral capsule for Beta, Preview, Coming soon and calendar kinds.
struct SettingsBadge: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color.secondary.opacity(0.16)))
            .fixedSize()
    }
}
