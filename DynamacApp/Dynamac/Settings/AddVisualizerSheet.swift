import Defaults
import SwiftUI

/// Collects a name, a Lottie JSON address and a speed. The address is validated, never force-unwrapped.
struct AddVisualizerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Default(.customVisualizers) private var visualizers
    @Default(.selectedVisualizer) private var selected
    @State private var name = ""
    @State private var address = ""
    @State private var speed = 1.0

    /// Accepts only web addresses that name a host.
    static func validatedURL(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host(), !host.isEmpty
        else { return nil }
        return url
    }

    private var url: URL? { Self.validatedURL(address) }
    private var canAdd: Bool { url != nil && !name.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Add animation").font(.system(size: 17, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)
            VStack(alignment: .leading, spacing: 4) {
                TextField("Lottie JSON address", text: $address)
                    .textFieldStyle(.roundedBorder)
                if !address.isEmpty && url == nil {
                    Text("Enter a full web address that starts with https://")
                        .font(.system(size: 11)).foregroundStyle(.red)
                }
            }
            SettingsSliderRow(
                title: "Speed", valueText: speed.formatted(.number.precision(.fractionLength(1))) + "x",
                value: $speed, range: 0...2, step: 0.1)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add") { add() }
                    .buttonStyle(.borderedProminent)
                    .tint(DynamacPalette.cobalt)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canAdd)
            }
        }
        .padding(24)
        .frame(width: 420)
    }

    private func add() {
        guard let url else { return }
        let item = CustomVisualizer(
            UUID: UUID(), name: name.trimmingCharacters(in: .whitespaces), url: url, speed: CGFloat(speed))
        visualizers.append(item)
        if selected == nil { selected = item }
        dismiss()
    }
}
