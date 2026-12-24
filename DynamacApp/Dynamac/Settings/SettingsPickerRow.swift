import SwiftUI

/// Label on the left, menu picker on the right.
struct SettingsPickerRow<Value: Hashable, Options: View>: View {
    let title: String
    var detail: String?
    var badge: String?
    @Binding var selection: Value
    @ViewBuilder var options: () -> Options

    var body: some View {
        HStack(spacing: 16) {
            SettingsRowLabel(title: title, detail: detail, badge: badge)
                .accessibilityHidden(true)
            Spacer(minLength: 16)
            Picker(title, selection: $selection, content: options)
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
        }
    }
}
