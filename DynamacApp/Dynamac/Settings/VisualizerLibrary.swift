import Defaults
import SwiftUI

/// Saved Lottie animations for the music live activity. Names only; nothing is fetched here.
struct VisualizerLibrary: View {
    @Default(.customVisualizers) private var visualizers
    @Default(.selectedVisualizer) private var selected
    @State private var adding = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if visualizers.isEmpty {
                Text("No custom animations yet.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            ForEach(visualizers, id: \.UUID) { item in
                HStack(spacing: 10) {
                    Button { selected = item } label: {
                        HStack(spacing: 8) {
                            Image(systemName: selected == item ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(selected == item ? DynamacPalette.cobaltInkOnDark : Color.secondary)
                            Text(item.name).font(.system(size: 13))
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.name)
                    .accessibilityAddTraits(selected == item ? .isSelected : [])
                    Button(role: .destructive) { remove(item) } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove \(item.name)")
                    .help("Remove \(item.name)")
                }
            }
            SettingsActionButton(title: "Add animation", systemImage: "plus", isProminent: false) { adding = true }
        }
        .sheet(isPresented: $adding) { AddVisualizerSheet() }
    }

    private func remove(_ item: CustomVisualizer) {
        visualizers.removeAll { $0.UUID == item.UUID }
        if selected == item { selected = visualizers.first }
    }
}
