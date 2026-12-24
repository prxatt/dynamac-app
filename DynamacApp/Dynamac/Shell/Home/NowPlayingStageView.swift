import Defaults
import SwiftUI

/// Now Playing with the whole tab: no card, the aura behind everything, the cover and its controls centred as
/// one composition. A button swaps the controls for real-time lyrics and back.
struct NowPlayingStageView: View {
    let albumArtNamespace: Namespace.ID

    @EnvironmentObject private var vm: DynamacViewModel
    @ObservedObject private var musicManager = MusicManager.shared
    @Default(.dynamacGlassStyle) private var glassStyle
    @Default(.enableLyrics) private var lyricsEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showLyrics = false
    @State private var sliderValue: Double = 0
    @State private var lastDragged: Date = .distantPast
    @State private var dragging = false

    private var isEmpty: Bool { musicManager.songTitle.isEmpty }
    private var artEdge: CGFloat { showLyrics ? 120 : 150 }
    private var primary: Color { DynamacChrome.primaryLabel(for: glassStyle) }

    var body: some View {
        // The cover is as tall as the text block beside it, whatever the title's length or the column showing.
        CoverBesideText(spacing: 30, minCover: artEdge, maxCover: showLyrics ? 170 : 240, alignment: .center) {
            GeometryReader { proxy in
                AlbumArtView(vm: vm, albumArtNamespace: albumArtNamespace, maxEdge: min(proxy.size.width, proxy.size.height))
                    .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
            }

            Group {
                if showLyrics { lyricsColumn } else { infoColumn }
            }
            .frame(maxWidth: 440)
            .transition(.opacity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .padding(.horizontal, 28)
        .padding(.vertical, 6)
        .animation(reduceMotion ? nil : .smooth(duration: 0.32), value: showLyrics)
        .onChange(of: musicManager.lyricsMissing) { _, missing in if missing { showLyrics = false } }
        .overlay(alignment: .bottomTrailing) {
            if !isEmpty { TakeoverEntryButton().padding(.trailing, 6).padding(.bottom, 2) }
        }
    }

    // MARK: Info

    private var infoColumn: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(isEmpty ? "Nothing playing" : musicManager.songTitle)
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(primary)
                .lineLimit(2)
                .minimumScaleFactor(0.72)
                .fixedSize(horizontal: false, vertical: true)

            Text(musicManager.artistName)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(artistColor)
                .lineLimit(1)

            if lyricsEnabled, !isEmpty { currentLine }

            VStack(spacing: 4) {
                slider
                controlRow
            }
            .padding(.top, 6)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var currentLine: some View {
        TimelineView(.animation(minimumInterval: 0.1, paused: !musicManager.isPlaying || vm.notchState != .open)) { clock in
            let elapsed = musicManager.estimatedPlaybackPosition(at: clock.date)
            let line = musicManager.syncedLyrics.isEmpty ? "" : musicManager.lyricLine(at: elapsed)
            Text(line)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(primary.opacity(0.92))
                .lineLimit(2)
                .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
                .id(line)
                .transition(reduceMotion ? .identity : .opacity.combined(with: .offset(y: 5)))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: line)
        }
        .padding(.top, 2)
    }

    private var artistColor: Color {
        guard Defaults[.playerColorTinting] else { return DynamacChrome.secondaryLabel(for: glassStyle) }
        return Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: glassStyle == .liquidLight ? 0.35 : 0.8)
    }

    private var slider: some View {
        TimelineView(.animation(minimumInterval: 0.1, paused: !musicManager.isPlaying || musicManager.playbackRate <= 0 || vm.notchState != .open)) { timeline in
            MusicSliderView(
                sliderValue: $sliderValue,
                duration: .constant(musicManager.songDuration),
                lastDragged: $lastDragged,
                color: musicManager.avgColor,
                dragging: $dragging,
                clock: .current(of: musicManager, at: timeline.date),
                labelColor: .white.opacity(0.88)
            ) { position in musicManager.seek(to: position) }
        }
        .frame(height: 30)
    }

    /// The transport sits centred under the bar; the lyrics button takes the matching space on the right.
    private var controlRow: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: 30, height: 30)
            MusicTransportRow(overPicture: true)
            // No button for a song without lyrics: the space stays so the controls remain centred.
            if lyricsEnabled && musicManager.lyricsMissing { Color.clear.frame(width: 30, height: 30) } else { lyricsButton }
        }
    }

    private var lyricsButton: some View {
        Button { showLyrics.toggle() } label: {
            Image(systemName: showLyrics ? "text.quote" : "text.quote")
                .font(.system(size: 13, weight: .semibold))
                .symbolVariant(showLyrics ? .fill : .none)
                .foregroundStyle(showLyrics ? Color.white : DynamacChrome.controlIcon(for: glassStyle))
                .frame(width: 30, height: 30)
                .background(Circle().fill(.white.opacity(showLyrics ? 0.22 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(DynamacPressStyle(scale: 0.92))
        .accessibilityLabel(showLyrics ? "Hide lyrics" : "Show lyrics")
        .help(showLyrics ? "Back to the controls" : "Lyrics in real time. Scroll to read ahead.")
    }

    // MARK: Lyrics

    private var lyricsColumn: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(musicManager.songTitle).font(.system(size: 14, weight: .bold)).foregroundStyle(primary).lineLimit(1)
                Text(musicManager.artistName).font(.system(size: 12, weight: .medium)).foregroundStyle(artistColor).lineLimit(1)
                Spacer(minLength: 0)
                lyricsButton
            }
            LyricsPanel(paused: vm.notchState != .open).frame(height: 120)
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                MusicTransportRow().frame(maxWidth: 260)
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(.plain)
    }
}
