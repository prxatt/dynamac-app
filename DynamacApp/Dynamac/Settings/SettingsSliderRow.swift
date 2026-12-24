import SwiftUI

/// Label, live value and a slider underneath.
struct SettingsSliderRow: View {
    let title: String
    var detail: String?
    let valueText: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SettingsRowLabel(title: title, detail: detail)
                Spacer(minLength: 16)
                Text(valueText)
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .accessibilityHidden(true)
            Slider(value: $value, in: range, step: step)
                .accessibilityLabel(title)
                .accessibilityValue(valueText)
        }
    }
}
