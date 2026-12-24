import AppKit
import Combine
import Defaults
import SwiftUI

/// Placeholder shown when there is neither album art nor a player icon.
let defaultImage: NSImage = NSImage(systemSymbolName: "heart.fill", accessibilityDescription: "No album art") ?? NSImage()

/// Single source of truth for what is playing. It owns one `MediaController` at a time, mirrors its
/// state into published fields and forwards commands. Used from the main thread.
final class MusicManager: ObservableObject {
    static let shared = MusicManager()

    // MARK: Track
    @Published var songTitle: String = ""
    @Published var artistName: String = ""
    @Published var album: String = ""
    @Published var albumArt: NSImage = defaultImage
    @Published var usingAppIconForArtwork: Bool = false
    @Published var avgColor: NSColor = .white
    /// A nudge, in seconds, for lyrics that run early or late against the playback clock. Per song, never saved.
    @Published var lyricsOffset: Double = 0
    /// The cover's own colors, darkest to lightest, for the Now Playing background.
    @Published var albumPalette: [NSColor] = []
    @Published var bundleIdentifier: String?

    // MARK: Playback
    @Published var isPlaying: Bool = false
    @Published var isPlayerIdle: Bool = true
    @Published var songDuration: TimeInterval = 0
    @Published var elapsedTime: TimeInterval = 0
    @Published var timestampDate: Date = Date()
    @Published var playbackRate: Double = 1
    @Published var isShuffled: Bool = false
    @Published var repeatMode: RepeatMode = .off
    @Published var volume: Double = 0.5
    @Published var volumeControlSupported: Bool = false
    @Published var canFavoriteTrack: Bool = false
    @Published var isFavoriteTrack: Bool = false

    // MARK: Lyrics (filled by MusicManager+Lyrics.swift)
    @Published var currentLyrics: String = ""
    @Published var isFetchingLyrics: Bool = false
    @Published var syncedLyrics: [(time: Double, text: String)] = []
    @Published var lyricsStatus: LyricsStatus = .idle

    // MARK: UI flags
    @Published var isFlipping: Bool = false
    @Published var isTransitioning: Bool = false

    /// False until the first system check says otherwise, so reading it early is always safe.
    @Published private(set) var isNowPlayingDeprecated: Bool = false

    let animations = DynamacAnimations()
    var coordinator: DynamacViewCoordinator { DynamacViewCoordinator.shared }

    // MARK: Internal state
    @MainActor var activeController: (any MediaController)?
    @MainActor var controllerCancellables = Set<AnyCancellable>()
    @MainActor var didApplyMetadataFallback = false
    @MainActor var metadataFailureStreak = 0
    @MainActor var metadataFallbackTask: Task<Void, Never>?
    var lyricsTask: Task<Void, Never>?
    var lyricsRequestID = UUID()
    var lyricsTrackKey: String?

    private var lastContentKey = ""
    private var lastArtworkSize = 0
    private var flipTask: Task<Void, Never>?
    private var idleTask: Task<Void, Never>?
    private var artworkTask: Task<Void, Never>?
    private var bootstrapTask: Task<Void, Never>?
    private var lyricsObserver: AnyCancellable?
    private var controllerChangeObserver: NSObjectProtocol?

    private init() {
        // Reading Defaults[.mediaController] here would re-enter `shared` through the key's default,
        // so the first controller is created from a task once initialisation is over.
        controllerChangeObserver = NotificationCenter.default.addObserver(
            forName: .mediaControllerChanged, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.activateSelectedController(resetFallback: true) }
        }
        lyricsObserver = Defaults.publisher(.enableLyrics)
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.lyricsTrackKey = nil
                    self.refreshLyrics(bundleIdentifier: self.bundleIdentifier, title: self.songTitle,
                                       artist: self.artistName, album: self.album, duration: self.songDuration)
                }
            }
        bootstrapTask = Task { @MainActor [weak self] in
            if let deprecated = try? await MediaChecker.checkDeprecationStatus() {
                self?.isNowPlayingDeprecated = deprecated
            }
            guard !Task.isCancelled else { return }
            self?.activateSelectedController(resetFallback: true)
        }
    }

    /// Test seam: a manager that starts with a given controller and no system checks.
    @MainActor
    init(controller: any MediaController) {
        setActiveController(controller)
    }

    // MARK: - Controller selection

    @MainActor
    func instantiateController(for type: MediaControllerType) -> (any MediaController)? {
        switch type {
        case .nowPlaying: NowPlayingController.resourcesPresent ? NowPlayingController() : nil
        case .appleMusic: AppleMusicController()
        case .spotify: SpotifyController()
        case .youtubeMusic: YouTubeMusicController()
        }
    }

    @MainActor
    func activateSelectedController(resetFallback: Bool) {
        if resetFallback {
            didApplyMetadataFallback = false
            metadataFailureStreak = 0
        }
        var type = Defaults[.mediaController]
        if type == .nowPlaying && isNowPlayingDeprecated {
            type = .appleMusic
            Defaults[.mediaController] = .appleMusic
        }
        guard let controller = instantiateController(for: type) ?? instantiateController(for: .appleMusic) else { return }
        setActiveController(controller)
        scheduleMetadataFallbackProbe()
    }

    @MainActor
    func setActiveController(_ controller: any MediaController) {
        controllerCancellables.removeAll()
        activeController?.shutdown()
        activeController = controller
        let identity = ObjectIdentifier(controller)
        let mainQueue = DispatchQueue.main
        controller.playbackStatePublisher
            .receive(on: mainQueue)
            .sink { [weak self] state in
                MainActor.assumeIsolated { self?.receive(state, from: identity) }
            }
            .store(in: &controllerCancellables)
        assign(\.volumeControlSupported, controller.supportsVolumeControl)
        assign(\.canFavoriteTrack, controller.supportsFavorite)
    }

    /// Emissions from a controller that has since been replaced are dropped.
    @MainActor
    func receive(_ state: PlaybackState, from controller: ObjectIdentifier) {
        guard let active = activeController, ObjectIdentifier(active) == controller else { return }
        update(from: state)
    }

    // MARK: - State mirroring

    /// Published properties notify on every assignment, so only write when the value differs.
    private func assign<T: Equatable>(_ keyPath: ReferenceWritableKeyPath<MusicManager, T>, _ value: T) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
    }

    @MainActor
    private func update(from state: PlaybackState) {
        let providerID = state.bundleIdentifier.isEmpty ? nil : state.bundleIdentifier
        let contentKey = [state.title, state.artist, state.album, state.bundleIdentifier].joined(separator: "\u{1F}")
        let contentChanged = contentKey != lastContentKey
        let bundleChanged = providerID != bundleIdentifier
        let wasPlaying = isPlaying
        let artworkChanged = (state.artwork?.count ?? 0) != lastArtworkSize

        if contentChanged {
            lastContentKey = contentKey
            lastArtworkSize = 0
            triggerFlip()
            assign(\.songTitle, state.title)
            assign(\.artistName, state.artist)
            assign(\.album, state.album)
            if state.artwork == nil { showFallbackArtwork(for: providerID) }
        }
        if bundleChanged {
            bundleIdentifier = providerID
            assign(\.volumeControlSupported, activeController?.supportsVolumeControl ?? false)
        }
        assign(\.canFavoriteTrack, activeController?.supportsFavorite ?? false)

        if artworkChanged || (contentChanged && state.artwork != nil) {
            if let data = state.artwork { applyArtwork(data, forKey: contentKey) }
            else if !contentChanged { showFallbackArtwork(for: providerID) }
            lastArtworkSize = state.artwork?.count ?? 0
        }

        let timeChanged = elapsedTime != state.currentTime || songDuration != state.duration
        let rateChanged = playbackRate != state.playbackRate
        assign(\.songDuration, state.duration)
        assign(\.elapsedTime, state.currentTime)
        assign(\.playbackRate, state.playbackRate)
        assign(\.isShuffled, state.isShuffled)
        assign(\.repeatMode, state.repeatMode)
        assign(\.isFavoriteTrack, state.isFavorite)
        assign(\.volume, state.volume)
        if timeChanged || rateChanged || timestampDate != state.lastUpdated {
            timestampDate = state.lastUpdated
        }

        if wasPlaying != state.isPlaying {
            isPlaying = state.isPlaying
            updateIdleState(playing: state.isPlaying)
        }
        if state.isPlaying { LastPlayedStore.save(title: state.title, artist: state.artist) }

        refreshLyrics(bundleIdentifier: providerID, title: state.title, artist: state.artist,
                      album: state.album, duration: state.duration)
        trackMetadataHealth(of: state)

        if state.isPlaying && (!wasPlaying || contentChanged || bundleChanged) { showSneakPeekIfWanted() }
    }

    // MARK: - Artwork

    @MainActor
    private func showFallbackArtwork(for bundle: String?) {
        artworkTask?.cancel()
        usingAppIconForArtwork = true
        albumArt = bundle.flatMap(AppIconAsNSImage(for:)) ?? defaultImage
        avgColor = .white
        calculatePalette()
    }

    @MainActor
    private func applyArtwork(_ data: Data, forKey key: String) {
        artworkTask?.cancel()
        artworkTask = Task { @MainActor [weak self] in
            let image = await Task.detached(priority: .utility) { ArtworkThumbnail.make(from: data) }.value
            guard !Task.isCancelled, let self, let image, self.lastContentKey == key else { return }
            self.usingAppIconForArtwork = false
            self.updateAlbumArt(newAlbumArt: image)
            if self.isPlaying { self.showSneakPeekIfWanted() }
        }
    }

    func updateAlbumArt(newAlbumArt: NSImage) {
        albumArt = newAlbumArt
        calculateAverageColor()
        calculatePalette()
    }

    func calculatePalette() {
        let image = albumArt
        image.palette { [weak self] colors in
            guard let self, self.albumArt === image, !colors.isEmpty else { return }
            self.albumPalette = colors
        }
    }

    func calculateAverageColor() {
        guard Defaults[.coloredSpectrogram] else { return }
        let image = albumArt
        image.averageColor { [weak self] color in
            guard let self, let color, self.albumArt === image else { return }
            self.avgColor = color
        }
    }

    // MARK: - Flip, idle, sneak peek

    private func triggerFlip() {
        flipTask?.cancel()
        isFlipping = true
        flipTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            if Task.isCancelled { return }
            self?.isFlipping = false
        }
    }

    /// Goes false at once on play; goes true only after `waitInterval` seconds of staying paused.
    @MainActor
    private func updateIdleState(playing: Bool) {
        idleTask?.cancel()
        if playing {
            setIdle(false)
            return
        }
        let wait = max(0, Defaults[.waitInterval])
        idleTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled, let self, !self.isPlaying else { return }
            self.setIdle(true)
        }
    }

    @MainActor
    private func setIdle(_ idle: Bool) {
        guard isPlayerIdle != idle else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            isPlayerIdle = idle
        } else {
            withAnimation(animations.animation) { isPlayerIdle = idle }
        }
    }

    @MainActor
    private func showSneakPeekIfWanted() {
        guard Defaults[.enableSneakPeek], !songTitle.isEmpty, !artistName.isEmpty else { return }
        switch Defaults[.sneakPeekStyles] {
        case .standard: coordinator.toggleSneakPeek(status: true, type: .music)
        case .inline: coordinator.toggleExpandingView(status: true, type: .music)
        }
    }

    // MARK: - Position

    func estimatedPlaybackPosition(at date: Date = Date()) -> TimeInterval {
        PlaybackState.position(currentTime: elapsedTime, duration: songDuration, rate: playbackRate,
                               isPlaying: isPlaying, updatedAt: timestampDate, at: date)
    }

    // MARK: - Commands

    private func perform(_ work: @escaping @MainActor (any MediaController) async -> Void) {
        Task { @MainActor [weak self] in
            guard let controller = self?.activeController else { return }
            await work(controller)
        }
    }

    func playPause() { togglePlay() }
    func play() { perform { await $0.play() } }
    func pause() { perform { await $0.pause() } }
    func togglePlay() { perform { await $0.togglePlay() } }
    func nextTrack() { perform { await $0.nextTrack() } }
    func previousTrack() { perform { await $0.previousTrack() } }
    func toggleShuffle() { perform { await $0.toggleShuffle() } }
    func toggleRepeat() { perform { await $0.toggleRepeat() } }

    func seek(to position: TimeInterval) {
        let target = max(0, position.isFinite ? position : 0)
        elapsedTime = target
        timestampDate = Date()
        perform { await $0.seek(to: target) }
    }

    func skip(seconds: TimeInterval) {
        var target = max(0, estimatedPlaybackPosition() + seconds)
        if songDuration > 0 { target = min(target, songDuration) }
        seek(to: target)
    }

    func setVolume(to level: Double) {
        let clamped = min(1, max(0, level.isFinite ? level : 0))
        assign(\.volume, clamped)
        perform { await $0.setVolume(clamped) }
    }

    /// Flips the favourite flag; a source that cannot favourite ignores it.
    func toggleFavoriteTrack() {
        if !canFavoriteTrack { return }
        setFavorite(!isFavoriteTrack)
    }

    func setFavorite(_ favorite: Bool) {
        guard canFavoriteTrack else { return }
        assign(\.isFavoriteTrack, favorite)
        perform { await $0.setFavorite(favorite) }
    }

    func dislikeCurrentTrack() { setFavorite(false) }

    func openMusicApp() {
        let target = bundleIdentifier ?? Defaults[.mediaController].bundleIdentifier
        guard let target, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: target) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    /// Asks the active player to refresh now, but only if its app is already open.
    func forceUpdate() {
        perform { controller in
            guard controller.isActive() else { return }
            if let youtube = controller as? YouTubeMusicController {
                await youtube.pollPlaybackState()
            } else {
                await controller.updatePlaybackInfo()
            }
        }
    }

    /// Reads the real volume of Music or Spotify once and adopts it when it differs noticeably.
    func syncVolumeFromActiveApp() async {
        let provider: String? = await MainActor.run {
            [bundleIdentifier, Defaults[.mediaController].bundleIdentifier]
                .compactMap { $0 }
                .first { $0 == "com.apple.Music" || $0 == "com.spotify.client" }
        }
        guard let provider else { return }
        let script = "tell application id \"\(provider)\" to return sound volume"
        guard let result = try? await AppleScriptHelper.executeIfRunning(bundleID: provider, script),
              let percent = result.numericValue else { return }
        let actual = min(1, max(0, percent / 100))
        await MainActor.run {
            if abs(actual - volume) > 0.01 { volume = actual }
        }
    }

    // MARK: - Teardown

    func destroy() {
        let teardown: @MainActor () -> Void = { [self] in
            bootstrapTask?.cancel()
            flipTask?.cancel()
            idleTask?.cancel()
            artworkTask?.cancel()
            lyricsTask?.cancel()
            metadataFallbackTask?.cancel()
            lyricsObserver = nil
            if let controllerChangeObserver { NotificationCenter.default.removeObserver(controllerChangeObserver) }
            controllerChangeObserver = nil
            controllerCancellables.removeAll()
            activeController?.shutdown()
            activeController = nil
        }
        if Thread.isMainThread {
            MainActor.assumeIsolated(teardown)
        } else {
            Task { @MainActor in teardown() }
        }
    }
}
