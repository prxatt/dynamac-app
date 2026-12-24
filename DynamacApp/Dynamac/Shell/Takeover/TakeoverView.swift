import Defaults
import SwiftUI

/// Full-screen Now Playing: the silk is the picture. Cover, title and artist sit bottom left; lyrics float over the
/// silk; a short glance at the day can sit top left. Everything but the silk stays quiet until the pointer moves.
struct TakeoverView: View {
    let notchWidth: CGFloat
    let onClose: () -> Void

    @ObservedObject private var musicManager = MusicManager.shared
    @ObservedObject private var board = IntentPlanBoard.shared
    @Default(.enableLyrics) private var lyricsEnabled
    @Default(.dynamacGlassStyle) private var glassStyle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var progress: CGFloat = 0
    /// Opacity of the words and buttons: in after the screen has opened, out before it closes.
    @State private var chrome: Double = 0
    @State private var showLyrics = false
    @State private var showDay = false
    @State private var controlsVisible = true
    @State private var hideTask: Task<Void, Never>?
    @State private var sliderValue: Double = 0
    @State private var lastDragged: Date = .distantPast
    @State private var dragging = false

    private var isEmpty: Bool { musicManager.songTitle.isEmpty }
    /// Height reserved for the progress bar and transport, and how far the title and artist travel when they leave.
    private static let controlsBlock: CGFloat = 102
    private static let controlsShift: CGFloat = controlsBlock + 6
    /// Lyrics are on, and either present, still loading, or being retried. Not for a song that has none.
    private var lyricsOffered: Bool { !lyricsEnabled || !musicManager.lyricsMissing }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                // The silk starts a touch enlarged and settles as the screen opens, like a curtain finding its place.
                ZStack {
                    aura
                    legibility
                }
                .scaleEffect(reduceMotion ? 1 : 1.10 - 0.10 * progress, anchor: .top)
                content(in: geo.size)
                    .opacity(chrome)
            }
            .clipShape(TakeoverReveal(progress: progress, notchWidth: notchWidth, screen: geo.size))
            // A thin rim of light rides the opening edge and fades as the screen settles.
            .overlay {
                TakeoverReveal(progress: progress, notchWidth: notchWidth, screen: geo.size)
                    .stroke(.white.opacity(0.55 * sin(Double(progress) * .pi)), lineWidth: 1.4)
                    .blur(radius: 2.5)
                    .allowsHitTesting(false)
            }
            .opacity(reduceMotion ? Double(progress) : 1)
            .contentShape(Rectangle())
            .onContinuousHover { _ in pointerMoved() }
            .onAppear {
                withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .timingCurve(0.22, 1, 0.36, 1, duration: 0.8)) { progress = 1 }
                withAnimation(.easeOut(duration: 0.5).delay(reduceMotion ? 0 : 0.42)) { chrome = 1 }
                pointerMoved()
            }
            .onReceive(NotificationCenter.default.publisher(for: .dynamacTakeoverWillLeave)) { _ in
                // The words and buttons go first, then the silk folds back up into the notch.
                withAnimation(.easeOut(duration: 0.18)) { chrome = 0 }
                withAnimation(reduceMotion ? .easeIn(duration: 0.18) : .timingCurve(0.65, 0, 0.35, 1, duration: 0.56).delay(0.14)) { progress = 0 }
            }
        }
        .ignoresSafeArea()
    }

    // MARK: Layers

    @ViewBuilder
    private var aura: some View {
        if musicManager.songTitle.isEmpty {
            LinearGradient(colors: [Color(white: 0.08), Color(white: 0.02)], startPoint: .top, endPoint: .bottom)
        } else {
            AlbumAura(
                palette: musicManager.albumPalette,
                seed: musicManager.songTitle + "\u{1F}" + musicManager.artistName,
                duration: musicManager.songDuration,
                playing: musicManager.isPlaying,
                animated: true,
                scrim: 0.08,
                detail: 0,
                pace: 1.7,
                energyBoost: 0.25)
        }
    }

    /// Soft shade in the corners that carry text, so white type holds on any cover.
    private var legibility: some View {
        ZStack {
            RadialGradient(colors: [.black.opacity(0.62), .clear], center: .bottomLeading, startRadius: 40, endRadius: 760)
            RadialGradient(colors: [.black.opacity(0.35), .clear], center: .bottomTrailing, startRadius: 20, endRadius: 420)
            if showDay { RadialGradient(colors: [.black.opacity(0.4), .clear], center: .topLeading, startRadius: 20, endRadius: 520) }
            if showLyrics { RadialGradient(colors: [.black.opacity(0.5), .clear], center: UnitPoint(x: 0.78, y: 0.45), startRadius: 40, endRadius: 620) }
        }
        .animation(.easeOut(duration: 0.4), value: showLyrics)
        .animation(.easeOut(duration: 0.4), value: showDay)
        .allowsHitTesting(false)
    }

    // MARK: Content

    private func content(in size: CGSize) -> some View {
        let margin = max(40, size.width * 0.035)
        return ZStack {
            if showLyrics {
                LyricsPanel(paused: false, scale: max(1.5, size.width / 900))
                    .frame(width: min(size.width * 0.46, 820), height: size.height * 0.6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .padding(.trailing, margin * 1.4)
                    .transition(.opacity.combined(with: .offset(x: 24)))
            }
            if showDay {
                DayGlance()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(margin)
                    .transition(.opacity.combined(with: .offset(y: -10)))
            }
            nowPlaying(size: size)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .padding(margin)
            actions
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(margin)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: showLyrics)
        .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: showDay)
        .onChange(of: musicManager.lyricsMissing) { _, missing in if missing { showLyrics = false } }
    }

    private func nowPlaying(size: CGSize) -> some View {
        let minArt = min(170, max(110, size.width * 0.085))
        // The cover is as tall as everything beside it: title, artist and (while shown) the controls.
        return CoverBesideText(spacing: 24, minCover: minArt, maxCover: 280, alignment: .bottom) {
            Image(nsImage: musicManager.albumArt)
                .resizable().aspectRatio(1, contentMode: .fill)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 0.8))
                .shadow(color: .black.opacity(0.45), radius: 24, y: 12)
                .scaleEffect(musicManager.isPlaying ? 1 : 0.95)
                .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: musicManager.isPlaying)

            // The text block keeps the same height whether or not the controls show, so the cover never changes size.
            // When the controls leave, the title and artist glide down into their place along the cover's bottom edge.
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(isEmpty ? "Nothing playing" : musicManager.songTitle)
                        .font(.system(size: min(46, max(30, size.width * 0.026)), weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
                    Text(musicManager.artistName)
                        .font(.system(size: min(24, max(17, size.width * 0.0135)), weight: .medium))
                        .foregroundStyle(.white.opacity(0.78))
                        .lineLimit(1)
                }
                .offset(y: controlsVisible ? 0 : Self.controlsShift)
                .animation(reduceMotion ? nil : .smooth(duration: 0.7), value: controlsVisible)

                transport
                    .padding(.top, 14)
                    .frame(height: Self.controlsBlock, alignment: .top)
                    .opacity(controlsVisible ? 1 : 0)
                    .allowsHitTesting(controlsVisible)
                    .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: controlsVisible)
            }
            .frame(maxWidth: 640, alignment: .leading)
            .id(musicManager.songTitle)
            .transition(.opacity.combined(with: .offset(y: 8)))
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: musicManager.songTitle)
    }

    private var transport: some View {
        VStack(alignment: .leading, spacing: 8) {
            TimelineView(.animation(minimumInterval: 0.1, paused: !musicManager.isPlaying || musicManager.playbackRate <= 0)) { timeline in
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
            .frame(width: 420, height: 30)
            MusicTransportRow(overPicture: true).frame(width: 420)
        }
        .buttonStyle(.plain)
    }

    private var actions: some View {
        HStack(spacing: 10) {
            TakeoverIconButton(label: "Today", isOn: showDay, action: { showDay.toggle() }) { _ in
                Image(systemName: showDay ? "calendar.badge.clock" : "calendar").font(.system(size: 15, weight: .semibold))
            }
            // Only offered when there are lyrics to show; a song without any never gets the button or an empty panel.
            if lyricsOffered {
                TakeoverIconButton(label: showLyrics ? "Hide lyrics" : "Lyrics in real time", isOn: showLyrics, action: { showLyrics.toggle() }) { _ in
                    Image(systemName: "text.quote").font(.system(size: 15, weight: .semibold))
                }
            }
            TakeoverIconButton(label: "Back to the notch (Esc)", action: onClose) { hovering in
                TakeoverGlyph(closing: true, hovering: hovering)
            }
        }
        .opacity(controlsVisible ? 1 : 0.0)
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: controlsVisible)
    }

    // MARK: Pointer

    private func pointerMoved() {
        if !controlsVisible { controlsVisible = true }
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(for: .seconds(3.2))
            guard !Task.isCancelled else { return }
            controlsVisible = false
        }
    }
}

/// The silk grows out of the notch: a small rounded rectangle at the top centre that opens to the whole screen.
struct TakeoverReveal: Shape {
    var progress: CGFloat
    let notchWidth: CGFloat
    let screen: CGSize

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let t = min(1, max(0, progress))
        // The width leads: the notch widens first, then drops, so the opening reads as a sheet being drawn down.
        let wT = 1 - pow(1 - min(1, t * 1.35), 3)
        let hT = t * t * (3 - 2 * t)
        let startW = notchWidth, startH: CGFloat = 34
        let w = startW + (screen.width - startW) * wT
        let h = startH + (screen.height - startH) * hT
        // Hangs from the top edge like the notch itself: square at the top, rounded below, flattening to the screen.
        let radius = 22 * (1 - t)
        let frame = CGRect(x: (screen.width - w) / 2, y: 0, width: w, height: h)
        var path = Path()
        path.move(to: CGPoint(x: frame.minX, y: frame.minY))
        path.addLine(to: CGPoint(x: frame.maxX, y: frame.minY))
        path.addLine(to: CGPoint(x: frame.maxX, y: frame.maxY - radius))
        path.addQuadCurve(to: CGPoint(x: frame.maxX - radius, y: frame.maxY), control: CGPoint(x: frame.maxX, y: frame.maxY))
        path.addLine(to: CGPoint(x: frame.minX + radius, y: frame.maxY))
        path.addQuadCurve(to: CGPoint(x: frame.minX, y: frame.maxY - radius), control: CGPoint(x: frame.minX, y: frame.maxY))
        path.closeSubpath()
        return path
    }
}

/// A short look at today, over the silk: what is next, and the focus timer if one is running.
struct DayGlance: View {
    @ObservedObject private var board = IntentPlanBoard.shared
    @Default(.dynamacGlassStyle) private var glassStyle

    private var upcoming: [IntentScheduledEvent] {
        let now = IntentTime.agendaNowMinutes()
        return board.todayBand.events
            .filter { !$0.isAllDay && !$0.isDayObservance && $0.endMinutes > now }
            .sorted { $0.startMinutes < $1.startMinutes }
            .prefix(4).map { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Today").font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
            if board.focusPhase != .idle {
                HStack(spacing: 8) {
                    Image(systemName: "timer").font(.system(size: 13, weight: .semibold))
                    Text(board.focusPhase == .break ? "Break" : "Focus")
                    Text(timeText(board.focusPhase == .break ? board.breakSecondsLeft : board.secondsLeft)).monospacedDigit()
                }
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
            }
            if upcoming.isEmpty {
                Text("Nothing else on your calendar today.").font(.system(size: 14, weight: .medium)).foregroundStyle(.white.opacity(0.7))
            } else {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(upcoming) { event in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(IntentTime.minutesToLabel(event.startMinutes))
                                .font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit()
                                .foregroundStyle(.white.opacity(0.65)).frame(width: 64, alignment: .leading)
                            Text(event.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: 380, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func timeText(_ seconds: Int) -> String { String(format: "%d:%02d", max(0, seconds) / 60, max(0, seconds) % 60) }
}

