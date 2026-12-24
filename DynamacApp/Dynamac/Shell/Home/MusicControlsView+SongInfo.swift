//
//  MusicControlsView+SongInfo.swift
//  Dynamac — title, artist and the lyric line (or the offer to turn lyrics on).
//

import Defaults
import SwiftUI

extension MusicControlsView {
    /// Says what to do next, and names the player that is actually open.
    private static var emptyState: NowPlayingEmptyState {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        var open = Set<NowPlayingEmptyState.Player>()
        if running.contains("com.spotify.client") { open.insert(.spotify) }
        if running.contains("com.apple.Music") { open.insert(.appleMusic) }
        return .make(openPlayers: open, last: LastPlayedStore.load())
    }

    func songInfo(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            MarqueeText(
                shownTitle,
                font: .system(size: 18, weight: .bold),
                nsFont: .headline,
                textColor: titleColor,
                frameWidth: width
            )

            MarqueeText(
                shownArtist,
                font: .system(size: 12.5, weight: .medium),
                nsFont: .subheadline,
                textColor: artistColor,
                frameWidth: width
            )

            if lyricSlot == .none {
                EmptyView()
            } else if offersLyrics {
                lyricsOffer(width: width)
            } else if Defaults[.enableLyrics] && !musicManager.songTitle.isEmpty && !musicManager.lyricsMissing {
                lyricsLine(width: width)
            }
        }
    }

    private var shownTitle: Binding<String> {
        isEmpty ? .constant(Self.emptyState.title) : .constant(musicManager.songTitle)
    }

    private var shownArtist: Binding<String> {
        if isEmpty, musicManager.artistName.isEmpty { return .constant(Self.emptyState.detail) }
        return $musicManager.artistName
    }

    private var titleColor: Color {
        let remembered = isEmpty && Self.emptyState.isMemory
        return remembered
            ? DynamacChrome.secondaryLabel(for: glassStyle)
            : DynamacChrome.primaryLabel(for: glassStyle)
    }

    /// Tinted from the album colour. Lifted just enough to stay readable on light glass,
    /// and kept bright on dark surfaces.
    private var artistColor: Color {
        guard Defaults[.playerColorTinting] else {
            return DynamacChrome.secondaryLabel(for: glassStyle)
        }
        let base = Color(nsColor: musicManager.avgColor)
        return base.ensureMinimumBrightness(factor: glassStyle == .liquidLight ? 0.35 : 0.72)
    }

    private func lyricsOffer(width: CGFloat) -> some View {
        HStack(spacing: 6) {
            Button {
                Defaults[.enableLyrics] = true
            } label: {
                Label("Show lyrics", systemImage: "text.quote")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(Capsule().fill(.white.opacity(0.14)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Show lyrics. Sends track details to LRCLIB.")
            .help("Turn on lyrics (preview). Track, artist, album and duration are sent to LRCLIB.")

            Button {
                Defaults[.lyricsOfferHidden] = true
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .frame(width: 22, height: 24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Hide this suggestion")

            Spacer(minLength: 0)
        }
        .foregroundStyle(DynamacChrome.secondaryLabel(for: glassStyle))
        .frame(width: width, height: 24, alignment: .leading)
    }

    private func lyricsLine(width: CGFloat) -> some View {
        TimelineView(
            .animation(minimumInterval: 0.1, paused: !musicManager.isPlaying || vm.notchState != .open)
        ) { timeline in
            let elapsed = musicManager.estimatedPlaybackPosition(at: timeline.date)
            let paced = pacedUnsyncedLine(elapsed: elapsed)
            let line = lyricText(elapsed: elapsed, paced: paced)
            // Real lyrics are the headline; status messages stay quiet.
            let isStatus = musicManager.isFetchingLyrics || (musicManager.syncedLyrics.isEmpty && paced == nil)
            let full = lyricSlot == .full

            Text(line)
                .font(.system(size: isStatus ? 11 : (full ? 14 : 13), weight: isStatus ? .medium : .semibold))
                .foregroundStyle(
                    isStatus
                        ? DynamacChrome.secondaryLabel(for: glassStyle)
                        : DynamacChrome.primaryLabel(for: glassStyle).opacity(0.92)
                )
                .lineLimit(isStatus || !full ? 1 : 2)
                .minimumScaleFactor(0.85)
                .frame(width: width, height: isStatus ? 16 : (full ? 34 : 20), alignment: .leading)
                .id(line)
                .transition(reduceMotion ? .identity : .opacity.combined(with: .offset(y: 5)))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: line)
                .accessibilityLabel(line.isEmpty ? "Instrumental passage" : line)
        }
    }

    /// Without timing data, plain lyrics are paced across the song length: approximate but readable.
    private func pacedUnsyncedLine(elapsed: TimeInterval) -> String? {
        let lines = musicManager.currentLyrics
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard musicManager.syncedLyrics.isEmpty, !lines.isEmpty, musicManager.songDuration > 0 else { return nil }
        let progress = elapsed / musicManager.songDuration
        let index = min(lines.count - 1, max(0, Int(progress * Double(lines.count))))
        return lines[index]
    }

    /// What the lyric slot says: the current line, or why there isn't one.
    private func lyricText(elapsed: TimeInterval, paced: String?) -> String {
        guard !musicManager.isFetchingLyrics else { return "Loading lyrics…" }
        if !musicManager.syncedLyrics.isEmpty { return musicManager.lyricLine(at: elapsed) }
        if let paced { return paced }
        switch musicManager.lyricsStatus {
        case .unavailable: return "Lyrics service is busy, retrying…"
        case .failed: return "Lyrics service unreachable. Play again later"
        default: return "Not in the lyrics library yet"
        }
    }
}
