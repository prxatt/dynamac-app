import Defaults
import SwiftUI

/// Settings panel for choosing which controls appear on the Now Playing card.
struct MusicSlotConfigurationView: View {
    @Default(.musicControlSlots) private var storedSlots
    @ObservedObject private var music = MusicManager.shared

    private var slots: [MusicControlButton] { MusicSlotLayout.padded(storedSlots) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Playback controls")
                .font(.headline)
            Text("Drag a control onto a slot, drag slots to swap them, or click a control to add it.")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                ForEach(Array(slots.enumerated()), id: \.offset) { index, control in
                    slotTile(control, index: index)
                }
                Spacer(minLength: 8)
                trashTile
            }

            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(MusicControlButton.pickerOptions) { control in
                        paletteItem(control)
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)

            Button("Reset to Defaults") {
                storedSlots = MusicControlButton.defaultLayout
            }
        }
        .padding(.vertical, 4)
        .onAppear {
            if storedSlots.count != MusicSlotLayout.slotCount { storedSlots = slots }
        }
    }

    // MARK: Tiles

    private func slotTile(_ control: MusicControlButton, index: Int) -> some View {
        let tile = tileBody(icon: control.iconName, tint: tint(for: control), isEmpty: control == .none)
            .dropDestination(for: String.self) { items, _ in
                guard let payload = items.first.flatMap(MusicSlotLayout.Payload.init) else { return false }
                switch payload {
                case .control(let dropped): storedSlots = MusicSlotLayout.placing(dropped, at: index, in: slots)
                case .slot(let source): storedSlots = MusicSlotLayout.swapping(source, index, in: slots)
                }
                return true
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Slot \(index + 1)")
            .accessibilityValue(control == .none ? "Empty" : control.label)
        if control == .none {
            return AnyView(tile)
        }
        return AnyView(
            tile
                .draggable(MusicSlotLayout.Payload.slot(index).text)
                .accessibilityAction(named: "Clear slot") { storedSlots = MusicSlotLayout.clearing(index, in: slots) }
        )
    }

    private var trashTile: some View {
        tileBody(icon: "trash", tint: .secondary, isEmpty: false)
            .dropDestination(for: String.self) { items, _ in
                guard case .slot(let index)? = items.first.flatMap(MusicSlotLayout.Payload.init) else { return false }
                storedSlots = MusicSlotLayout.clearing(index, in: slots)
                return true
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Clear slot")
            .accessibilityHint("Drop a slot here to empty it")
    }

    private func tileBody(icon: String, tint: Color, isEmpty: Bool) -> some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(isEmpty ? Color.clear : Color.primary.opacity(0.08))
            .overlay {
                if isEmpty {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.secondary.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(tint)
                }
            }
            .frame(width: 44, height: 44)
    }

    private func paletteItem(_ control: MusicControlButton) -> some View {
        Button {
            storedSlots = MusicSlotLayout.placing(control, at: MusicSlotLayout.targetForQuickPlace(in: slots), in: slots)
        } label: {
            VStack(spacing: 4) {
                Image(systemName: control.iconName)
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 36, height: 30)
                Text(control.label)
                    .font(.caption2)
                    .lineLimit(1)
            }
            .frame(minWidth: 56)
        }
        .buttonStyle(.plain)
        .draggable(MusicSlotLayout.Payload.control(control).text)
        .accessibilityHint("Adds this control to the first empty slot")
    }

    /// Shuffle, repeat and favorite show red while they are switched on in the player.
    private func tint(for control: MusicControlButton) -> Color {
        switch control {
        case .shuffle where music.isShuffled: .red
        case .repeatMode where music.repeatMode != .off: .red
        case .favorite where music.isFavoriteTrack: .red
        default: .primary
        }
    }
}
