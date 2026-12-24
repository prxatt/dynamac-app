//
//  MusicControlsView+Transport.swift
//  Dynamac — the row of transport buttons.
//

import Defaults
import SwiftUI

/// The row of transport buttons. It needs nothing from the notch's view model, so the Now Playing stage and the
/// full-screen takeover can use it as well as the card.
struct MusicTransportRow: View {
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject var webcamManager = WebcamManager.shared
    @Default(.dynamacGlassStyle) var glassStyle
    /// Only the card with the mirror open is tight on space.
    var cameraExpanded = false
    /// Over a full-screen picture: white icons with a warm accent for "on", instead of colors that can vanish into the cover.
    var overPicture = false

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                ForEach(Array(visibleSlots.enumerated()), id: \.offset) { _, slot in
                    slotView(for: slot)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    /// Configured slots, padded or cut to the limit. Empty slots are dropped so the row
    /// stays centred under the bar.
    var visibleSlots: [MusicControlButton] {
        let limit = min(
            max(Defaults[.musicControlSlotLimit], MusicControlButton.minSlotCount),
            MusicControlButton.maxSlotCount
        )
        var slots = Defaults[.musicControlSlots]
        if slots.count < limit {
            slots.append(contentsOf: Array(repeating: MusicControlButton.none, count: limit - slots.count))
        }
        slots = Array(slots.prefix(limit)).filter { $0 != .none }

        // With the calendar, mirror and expanded camera all active, space is tight.
        let crowded = Defaults[.showCalendar]
            && Defaults[.showMirror]
            && webcamManager.cameraAvailable
            && cameraExpanded
        if crowded, slots.count >= 5 {
            slots = Array(slots.dropFirst().dropLast())
        }
        return slots
    }

    /// Description of a slot that is a plain icon button.
    private struct IconSlot {
        let symbol: String
        let scale: Image.Scale
        let label: String
        let tint: Color
        let run: () -> Void
    }

    private var iconTint: Color {
        overPicture ? Color.white.opacity(0.94) : DynamacChrome.controlIcon(for: glassStyle)
    }

    private var activeTint: Color {
        overPicture ? Color(red: 1.0, green: 0.86, blue: 0.42) : .red
    }

    /// Every slot that is drawn as a `HoverButton`, keyed by the slot it serves.
    private var iconSlots: [MusicControlButton: IconSlot] {
        let manager = musicManager
        return [
            .shuffle: IconSlot(
                symbol: "shuffle", scale: .small, label: "Shuffle",
                tint: manager.isShuffled ? activeTint : iconTint,
                run: { manager.toggleShuffle() }
            ),
            .previous: IconSlot(
                symbol: "backward.fill", scale: .medium, label: "Previous track",
                tint: iconTint,
                run: { manager.previousTrack() }
            ),
            .next: IconSlot(
                symbol: "forward.fill", scale: .medium, label: "Next track",
                tint: iconTint,
                run: { manager.nextTrack() }
            ),
            .repeatMode: IconSlot(
                symbol: repeatIcon, scale: .small, label: "Repeat",
                tint: manager.repeatMode == .off ? iconTint : activeTint,
                run: { manager.toggleRepeat() }
            ),
            .goBackward: IconSlot(
                symbol: "gobackward.15", scale: .small, label: "Back 15 seconds",
                tint: iconTint,
                run: { manager.skip(seconds: -15) }
            ),
            .goForward: IconSlot(
                symbol: "goforward.15", scale: .small, label: "Forward 15 seconds",
                tint: iconTint,
                run: { manager.skip(seconds: 15) }
            )
        ]
    }

    @ViewBuilder
    func slotView(for slot: MusicControlButton) -> some View {
        if let spec = iconSlots[slot] {
            HoverButton(icon: spec.symbol, iconColor: spec.tint, scale: spec.scale, action: spec.run)
                .accessibilityLabel(spec.label)
        } else if slot == .playPause {
            playPauseButton
        } else if slot == .favorite {
            FavoriteControlButton()
        } else if slot == .volume {
            VolumeControlView()
        }
    }

    private var playPauseButton: some View {
        let playing = musicManager.isPlaying
        return Button {
            musicManager.togglePlay()
        } label: {
            Image(systemName: playing ? "pause.fill" : "play.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Circle().fill(DynamacPalette.cobalt))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(playing ? "Pause" : "Play")
    }

    private var repeatIcon: String {
        musicManager.repeatMode == .one ? "repeat.1" : "repeat"
    }

    private var repeatIconColor: Color {
        musicManager.repeatMode == .off ? DynamacChrome.controlIcon(for: glassStyle) : .red
    }
}

extension MusicControlsView {
    var transportRow: some View { MusicTransportRow(cameraExpanded: vm.isCameraExpanded) }
}
