import SwiftUI

/// One switch row. Put it inside a `SettingsCard` so the switch style applies.
struct SettingsToggleRow: View {
    let title: String
    var detail: String?
    var badge: String?
    @Binding var isOn: Bool

    init(_ title: String, detail: String? = nil, badge: String? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.detail = detail
        self.badge = badge
        _isOn = isOn
    }

    var body: some View {
        Toggle(isOn: $isOn) {
            SettingsRowLabel(title: title, detail: detail, badge: badge)
        }
    }
}
