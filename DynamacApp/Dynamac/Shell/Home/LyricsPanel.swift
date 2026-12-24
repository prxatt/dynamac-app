import Defaults
import SwiftUI

/// Real-time lyrics: the current line is large and centred, the rest dim around it. It follows the song,
/// steps aside while you scroll, and a tap on a timed line jumps there.
struct LyricsPanel: View {
    @ObservedObject private var musicManager = MusicManager.shared
    /// Pauses the following while nothing is on screen.
    var paused = false
    /// Scales the type for the full-screen takeover.
    var scale: CGFloat = 1
    @Default(.enableLyrics) private var lyricsEnabled
    @Default(.dynamacGlassStyle) private var glassStyle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var heldUntil: Date = .distantPast
    @State private var held = false
    @State private var lastIndex = -1

    private struct Line: Identifiable {
        let id: Int
        let time: Double?
        let text: String
    }

    private var lines: [Line] {
        if !musicManager.syncedLyrics.isEmpty {
            return musicManager.syncedLyrics.enumerated().map { Line(id: $0.offset, time: $0.element.time, text: $0.element.text) }
        }
        let plain = musicManager.currentLyrics.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return plain.enumerated().map { Line(id: $0.offset, time: nil, text: $0.element) }
    }

    var body: some View {
        Group {
            if !lyricsEnabled { consent } else if lines.isEmpty { status } else { list }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: States

    private var consent: some View {
        VStack(spacing: 10) {
            Image(systemName: "text.quote").font(.system(size: 22, weight: .semibold))
            Text("Lyrics, line by line").font(.system(size: 15, weight: .bold))
            Text("Lookups go to LRCLIB and send the track, artist, album and length. Nothing else.")
                .font(.system(size: 11)).multilineTextAlignment(.center).opacity(0.8).frame(maxWidth: 300)
            Button { Defaults[.enableLyrics] = true } label: {
                Text("Turn on lyrics").font(.system(size: 12, weight: .semibold)).padding(.horizontal, 16).frame(height: 28)
                    .background(Capsule().fill(.white.opacity(0.2)))
            }.buttonStyle(DynamacPressStyle())
        }
        .foregroundStyle(DynamacChrome.primaryLabel(for: glassStyle))
    }

    private var status: some View {
        let text: String = {
            if musicManager.isFetchingLyrics { return "Loading lyrics…" }
            switch musicManager.lyricsStatus {
            case .unavailable: return "The lyrics service is busy. Trying again…"
            case .failed: return "The lyrics service can't be reached right now."
            default: return "This song isn't in the lyrics library (LRCLIB) yet."
            }
        }()
        return Text(text).font(.system(size: 13, weight: .medium))
            .foregroundStyle(DynamacChrome.secondaryLabel(for: glassStyle))
    }

    // MARK: Following list

    private var list: some View {
        let all = lines
        return ScrollViewReader { proxy in
            ZStack(alignment: .bottom) {
                TimelineView(.animation(minimumInterval: 0.1, paused: !musicManager.isPlaying || paused)) { clock in
                    let current = currentIndex(in: all, at: musicManager.estimatedPlaybackPosition(at: clock.date) + musicManager.lyricsOffset + MusicManager.lyricsLead)
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 10 * scale) {
                            Color.clear.frame(height: 40 * scale)
                            ForEach(all) { line in row(line, isCurrent: line.id == current) }
                            Color.clear.frame(height: 60 * scale)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .onChange(of: current) { _, new in follow(new, proxy: proxy) }
                    .onAppear { follow(current, proxy: proxy, animated: false) }
                }
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18),
                                             .init(color: .black, location: 0.8), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay { ScrollActivityMonitor { hold() }.allowsHitTesting(false) }

                if !musicManager.syncedLyrics.isEmpty {
                    syncNudge
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
                if held {
                    Button { resume(proxy: proxy, lines: all) } label: {
                        Label("Follow song", systemImage: "arrow.down.to.line")
                            .font(.system(size: 11, weight: .semibold)).padding(.horizontal, 12).frame(height: 26)
                            .background(Capsule().fill(.black.opacity(0.45)))
                            .overlay(Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 0.6))
                    }
                    .buttonStyle(DynamacPressStyle())
                    .padding(.bottom, 4)
                    .transition(.opacity.combined(with: .offset(y: 6)))
                }
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: held)
        }
    }

    /// For a version of the song that runs a little early or late: half a second at a time, forgotten with the song.
    private var syncNudge: some View {
        HStack(spacing: 2) {
            nudgeButton("minus", label: "Lyrics half a second later", step: -0.5)
            Text(musicManager.lyricsOffset == 0 ? "Sync" : String(format: "%+.1fs", musicManager.lyricsOffset))
                .font(.system(size: 10, weight: .semibold)).monospacedDigit().frame(minWidth: 34)
            nudgeButton("plus", label: "Lyrics half a second earlier", step: 0.5)
        }
        .foregroundStyle(DynamacChrome.primaryLabel(for: glassStyle).opacity(0.75))
        .padding(.horizontal, 4).frame(height: 24)
        .background(Capsule().fill(.black.opacity(0.22)))
        .opacity(0.8)
    }

    private func nudgeButton(_ symbol: String, label: String, step: Double) -> some View {
        Button { musicManager.lyricsOffset = max(-10, min(10, musicManager.lyricsOffset + step)) } label: {
            Image(systemName: symbol).font(.system(size: 9, weight: .bold)).frame(width: 20, height: 20).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }

    private func row(_ line: Line, isCurrent: Bool) -> some View {
        Button {
            if let time = line.time { musicManager.seek(to: time) }
        } label: {
            Text(line.text.isEmpty ? "♪" : line.text)
                .font(.system(size: (isCurrent ? 19 : 15) * scale, weight: isCurrent ? .bold : .semibold))
                .foregroundStyle(DynamacChrome.primaryLabel(for: glassStyle).opacity(isCurrent ? 1 : 0.42))
                .multilineTextAlignment(.leading)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: isCurrent)
        }
        .buttonStyle(.plain)
        .disabled(line.time == nil)
        .id(line.id)
        .accessibilityLabel(line.text)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    // MARK: Logic

    private func currentIndex(in lines: [Line], at elapsed: Double) -> Int {
        if lines.contains(where: { $0.time != nil }) {
            // Before the first timed line nothing is highlighted yet.
            var lower = 0, upper = lines.count
            while lower < upper {
                let middle = (lower + upper) / 2
                if (lines[middle].time ?? .infinity) <= elapsed { lower = middle + 1 } else { upper = middle }
            }
            return lower - 1
        }
        // Plain lyrics have no timing: spread them across the song length, as the card does.
        guard musicManager.songDuration > 0, !lines.isEmpty else { return 0 }
        return min(lines.count - 1, max(0, Int(elapsed / musicManager.songDuration * Double(lines.count))))
    }

    private func follow(_ index: Int, proxy: ScrollViewProxy, animated: Bool = true) {
        guard Date() >= heldUntil, index != lastIndex else { return }
        lastIndex = index
        withAnimation(animated && !reduceMotion ? .easeInOut(duration: 0.55) : nil) { proxy.scrollTo(max(0, index), anchor: .center) }
    }

    private func hold() {
        heldUntil = Date().addingTimeInterval(5)
        if !held { held = true }
        Task {
            try? await Task.sleep(for: .seconds(5.2))
            if Date() >= heldUntil { held = false }
        }
    }

    private func resume(proxy: ScrollViewProxy, lines: [Line]) {
        heldUntil = .distantPast
        held = false
        lastIndex = -1
        follow(currentIndex(in: lines, at: musicManager.estimatedPlaybackPosition() + musicManager.lyricsOffset + MusicManager.lyricsLead), proxy: proxy)
    }
}
