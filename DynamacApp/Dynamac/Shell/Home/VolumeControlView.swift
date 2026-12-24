//
//  VolumeControlView.swift
//  Dynamac — speaker button that reveals a small volume slider.
//

import Defaults
import SwiftUI

struct VolumeControlView: View {
    @ObservedObject private var musicManager = MusicManager.shared
    @Default(.dynamacGlassStyle) private var glassStyle

    @State private var showVolumeSlider = false
    @State private var volumeSliderValue: Double = 0
    @State private var dragging = false
    @State private var lastDragged: Date = .distantPast
    @State private var lastSent: Date = .distantPast

    /// At most one volume update per this interval while dragging.
    private static let sendInterval: TimeInterval = 0.1

    private var volume: Double { musicManager.volume }

    private var symbol: String {
        switch volumeSliderValue {
        case ...0: "speaker.slash.fill"
        case ..<0.33: "speaker.wave.1.fill"
        case ..<0.66: "speaker.wave.2.fill"
        default: "speaker.wave.3.fill"
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            Button {
                toggleSlider()
            } label: {
                Image(systemName: symbol)
                    .contentTransition(.symbolEffect(.replace))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(
                        musicManager.volumeControlSupported
                            ? DynamacChrome.controlIcon(for: glassStyle)
                            : DynamacChrome.mutedControlIcon(for: glassStyle)
                    )
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(musicManager.volumeControlSupported == false)
            .accessibilityLabel("Volume")
            .accessibilityValue("\(Int(volumeSliderValue * 100)) percent")

            if musicManager.volumeControlSupported && showVolumeSlider {
                CustomSlider(
                    value: $volumeSliderValue,
                    range: 0...1,
                    color: DynamacChrome.trackFill(for: glassStyle),
                    trackBackground: DynamacChrome.trackBackground(for: glassStyle),
                    dragging: $dragging,
                    lastDragged: $lastDragged,
                    onValueChange: { final in
                        // Always deliver the final value on release.
                        musicManager.setVolume(to: final)
                    },
                    onDragChange: { value in
                        sendThrottled(value)
                    }
                )
                .frame(width: 48, height: 8)
                .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .leading)))
                .accessibilityLabel("Volume level")
            }
        }
        .onAppear { volumeSliderValue = volume }
        .onChange(of: volume) { _, newValue in
            // Follow the player unless the user is dragging.
            if !dragging { volumeSliderValue = newValue }
        }
        .onChange(of: musicManager.volumeControlSupported) { _, supported in
            if !supported, showVolumeSlider {
                withAnimation(.easeInOut(duration: 0.2)) { showVolumeSlider = false }
            }
        }
    }

    private func toggleSlider() {
        guard musicManager.volumeControlSupported else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            showVolumeSlider.toggle()
        }
        if showVolumeSlider {
            // One-shot pull of the real app volume when the slider appears.
            Task { await MusicManager.shared.syncVolumeFromActiveApp() }
        }
    }

    private func sendThrottled(_ value: Double) {
        let now = Date()
        guard now.timeIntervalSince(lastSent) >= Self.sendInterval else { return }
        lastSent = now
        musicManager.setVolume(to: value)
    }
}
