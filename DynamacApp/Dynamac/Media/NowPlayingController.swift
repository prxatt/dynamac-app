import AppKit
import Combine
import Foundation

/// System-wide Now Playing through the bundled adapter script, with MediaRemote for commands.
@MainActor
final class NowPlayingController: MediaController {
    private let stateBox = PlaybackStateBox(bundleIdentifier: "")
    var playbackStatePublisher: AnyPublisher<PlaybackState, Never> { stateBox.publisher }

    private static let musicID = "com.apple.Music"
    private static let spotifyID = "com.spotify.client"

    var supportsVolumeControl: Bool {
        [Self.musicID, Self.spotifyID].contains(stateBox.value.bundleIdentifier)
    }
    var supportsFavorite: Bool { stateBox.value.bundleIdentifier == Self.musicID }

    /// False when the adapter script or framework is not in the bundle.
    static var resourcesPresent: Bool {
        Bundle.main.path(forResource: "mediaremote-adapter", ofType: "pl") != nil && Bundle.main.privateFrameworksPath != nil
    }

    private var process: Process?
    private var restartTask: Task<Void, Never>?
    private var restarts = 0
    private var isShutDown = false

    init() {
        startStream()
    }

    // MARK: Stream

    private func startStream() {
        guard !isShutDown, process == nil else { return }
        guard let script = Bundle.main.path(forResource: "mediaremote-adapter", ofType: "pl"),
              let frameworks = Bundle.main.privateFrameworksPath
        else {
            NSLog("Dynamac media: adapter resources are missing; Now Playing is unavailable")
            return
        }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        task.arguments = [script, frameworks + "/MediaRemoteAdapter.framework", "stream", "--debounce=100"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice

        // The handler runs on a background queue, so this buffer is only ever touched there.
        var buffer = JSONLinesBuffer()
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            let updates = buffer.decodeUpdates(chunk)
            guard !updates.isEmpty else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.apply(updates) }
            }
        }
        task.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.streamEnded() }
            }
        }
        do {
            try task.run()
            process = task
        } catch {
            pipe.fileHandleForReading.readabilityHandler = nil
            NSLog("Dynamac media: could not start the Now Playing adapter: \(error.localizedDescription)")
        }
    }

    private func apply(_ updates: [NowPlayingUpdate]) {
        guard !isShutDown else { return }
        var state = stateBox.value
        for update in updates { state = state.applying(update) }
        stateBox.value = state
    }

    private func streamEnded() {
        process = nil
        guard !isShutDown, restarts < 3 else { return }
        restarts += 1
        restartTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            self?.startStream()
        }
    }

    func shutdown() {
        isShutDown = true
        restartTask?.cancel()
        restartTask = nil
        guard let running = process else { return }
        process = nil
        (running.standardOutput as? Pipe)?.fileHandleForReading.readabilityHandler = nil
        running.terminationHandler = nil
        if running.isRunning {
            running.terminate()
            DispatchQueue.global(qos: .utility).async { running.waitUntilExit() }
        }
    }

    // MARK: Commands

    func isActive() -> Bool { true }
    /// The stream pushes changes; the only refresh needed is bringing a dead stream back.
    func updatePlaybackInfo() async {
        if process == nil { restarts = 0; startStream() }
    }

    func play() async { SystemMediaRemote.send(.play) }
    func pause() async { SystemMediaRemote.send(.pause) }
    func togglePlay() async { SystemMediaRemote.send(.togglePlayPause) }
    func nextTrack() async { SystemMediaRemote.send(.next) }
    func previousTrack() async { SystemMediaRemote.send(.previous) }

    func seek(to time: Double) async {
        SystemMediaRemote.setElapsedTime(time)
        var state = stateBox.value
        state.currentTime = time
        state.lastUpdated = Date()
        stateBox.value = state
    }

    func toggleShuffle() async {
        var state = stateBox.value
        state.isShuffled.toggle()
        SystemMediaRemote.setShuffleMode(state.isShuffled ? 3 : 1)
        stateBox.value = state
    }

    /// off -> all -> one -> off. The stream may correct this a moment later and then wins.
    func toggleRepeat() async {
        var state = stateBox.value
        switch state.repeatMode {
        case .off: state.repeatMode = .all
        case .all: state.repeatMode = .one
        case .one: state.repeatMode = .off
        }
        SystemMediaRemote.setRepeatMode(state.repeatMode.rawValue)
        stateBox.value = state
    }

    func setVolume(_ level: Double) async {
        let provider = stateBox.value.bundleIdentifier
        guard supportsVolumeControl else { return }
        let percent = Int((min(1, max(0, level.isFinite ? level : 0)) * 100).rounded())
        _ = try? await AppleScriptHelper.executeIfRunning(
            bundleID: provider,
            "tell application id \"\(provider)\" to set sound volume to \(percent)")
        var state = stateBox.value
        state.volume = Double(percent) / 100
        stateBox.value = state
    }

    func setFavorite(_ favorite: Bool) async {
        guard supportsFavorite else { return }
        let script = "tell application id \"\(Self.musicID)\"\n\(AppleMusicController.favoriteStatement(favorite))\nend tell"
        _ = try? await AppleScriptHelper.executeIfRunning(bundleID: Self.musicID, script)
        var state = stateBox.value
        state.isFavorite = favorite
        stateBox.value = state
    }
}
