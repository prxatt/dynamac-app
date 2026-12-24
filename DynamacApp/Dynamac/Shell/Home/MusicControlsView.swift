//
//  MusicControlsView.swift
//  Dynamac — the Now Playing controls column: title, artist, lyric, timeline, transport.
//

import AppKit
import Defaults
import SwiftUI

struct MusicControlsView: View {
    @EnvironmentObject var vm: DynamacViewModel
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject var webcamManager = WebcamManager.shared

    var controlsMaxWidth: CGFloat = NowPlayingLayout.controlsMaxWidth
    var lyricSlot: LyricSlot = .full

    @State var columnWidth: CGFloat = NowPlayingLayout.controlsMaxWidth
    @State var sliderValue: Double = 0
    @State var lastDragged: Date = .distantPast
    @State var dragging = false

    @Default(.dynamacGlassStyle) var glassStyle
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    /// Lyrics are off until the listener opts in. Offer once, where the lyric would appear.
    var offersLyrics: Bool {
        !Defaults[.enableLyrics] && !Defaults[.lyricsOfferHidden] && !musicManager.songTitle.isEmpty
    }

    var lyricsVisible: Bool {
        lyricSlot != .none && (offersLyrics || (Defaults[.enableLyrics] && !musicManager.songTitle.isEmpty))
    }

    var isEmpty: Bool { musicManager.songTitle.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            songInfo(width: max(min(columnWidth, controlsMaxWidth), 40))

            // Timeline and transport share the full control width; the icons centre under the bar.
            VStack(alignment: .center, spacing: 5) {
                musicSlider
                transportRow
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: controlsMaxWidth, alignment: .leading)
        .buttonStyle(.plain)
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: MusicColumnWidthKey.self, value: proxy.size.width)
            }
        )
        .onPreferenceChange(MusicColumnWidthKey.self) { width in
            if abs(width - columnWidth) > 1 { columnWidth = width }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Timeline

    private var musicSlider: some View {
        TimelineView(
            .animation(
                minimumInterval: 0.1,
                paused: !musicManager.isPlaying || musicManager.playbackRate <= 0 || vm.notchState != .open
            )
        ) { timeline in
            MusicSliderView(
                sliderValue: $sliderValue,
                duration: .constant(musicManager.songDuration),
                lastDragged: $lastDragged,
                color: musicManager.avgColor,
                dragging: $dragging,
                clock: .current(of: musicManager, at: timeline.date)
            ) { position in
                musicManager.seek(to: position)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: lyricsVisible ? 26 : 30)
    }
}

/// Reports the column's laid-out width so marquees can size themselves to it.
struct MusicColumnWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = NowPlayingLayout.controlsMaxWidth

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
