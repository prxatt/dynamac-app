import AppKit
import Combine
import Foundation

/// YouTube Music desktop app (API Server plugin) over local HTTP, with a WebSocket for live updates
/// and a 2 second poll as the fallback while the socket is down.
@MainActor
final class YouTubeMusicController: MediaController {
    nonisolated static let bundleID = "com.github.th-ch.youtube-music"
    private static let baseURL = URL(string: "http://localhost:26538")!
    private static let pollInterval: Duration = .seconds(2)

    private let stateBox = PlaybackStateBox(bundleIdentifier: YouTubeMusicController.bundleID)
    var playbackStatePublisher: AnyPublisher<PlaybackState, Never> { stateBox.publisher }
    var supportsVolumeControl: Bool { true }
    var supportsFavorite: Bool { true }

    private let session: URLSession
    private let authenticator: YouTubeMusicAuthenticator

    private var socket: URLSessionWebSocketTask?
    private var socketConnected = false
    private var receiveTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var backoff = ReconnectBackoff()
    private var artworkSource: URL?
    private var launchObserver: NSObjectProtocol?
    private var quitObserver: NSObjectProtocol?
    private var isShutDown = false

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 5
        configuration.timeoutIntervalForResource = 10
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: configuration)
        let session = session
        authenticator = YouTubeMusicAuthenticator(baseURL: Self.baseURL) { request in
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            return (data, http)
        }

        let center = NSWorkspace.shared.notificationCenter
        launchObserver = center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard Self.isTarget(note) else { return }
            MainActor.assumeIsolated { self?.appLaunched() }
        }
        quitObserver = center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard Self.isTarget(note) else { return }
            MainActor.assumeIsolated { self?.appQuit() }
        }
        if isActive() { appLaunched() }
    }

    nonisolated private static func isTarget(_ note: Notification) -> Bool {
        (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier == bundleID
    }

    // MARK: App lifecycle

    func isActive() -> Bool { AppleScriptHelper.isRunning(Self.bundleID) }

    private func appLaunched() {
        guard !isShutDown else { return }
        Task { await updatePlaybackInfo() }
        connectSocket()
        startPolling()
    }

    private func appQuit() {
        stopPolling()
        dropSocket()
        reconnectTask?.cancel()
        backoff.reset()
        stateBox.value = PlaybackState(bundleIdentifier: Self.bundleID)
    }

    // MARK: Polling

    private func startPolling() {
        guard pollTask == nil, !socketConnected, !isShutDown else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.pollInterval)
                guard !Task.isCancelled, let self else { return }
                if self.socketConnected || !self.isActive() { self.stopPolling(); return }
                await self.updatePlaybackInfo()
            }
        }
    }

    private func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    func updatePlaybackInfo() async {
        guard !isShutDown, isActive() else { return }
        guard let song = await getJSON("song") as? [String: Any] else { return }
        apply(song)
        if let like = await getJSON("like-state") as? [String: Any] {
            var state = stateBox.value
            state.isFavorite = YouTubeMusicMapper.likeState(like)
            stateBox.value = state
        }
    }

    /// Everything `updatePlaybackInfo` reads, plus shuffle and repeat. Used when the notch opens.
    func pollPlaybackState() async {
        await updatePlaybackInfo()
        guard isActive() else { return }
        var state = stateBox.value
        if let shuffle = await getJSON("shuffle") as? [String: Any], let flag = YouTubeMusicMapper.bool(shuffle["state"]) {
            state.isShuffled = flag
        }
        if let repeatInfo = await getJSON("repeat-mode") as? [String: Any],
           let mode = YouTubeMusicMapper.repeatMode(repeatInfo["mode"]) {
            state.repeatMode = mode
        }
        stateBox.value = state
    }

    private func apply(_ object: [String: Any]) {
        let before = stateBox.value
        let merged = YouTubeMusicMapper.merge(object, into: before, now: Date())
        stateBox.value = merged
        if let source = YouTubeMusicMapper.imageSource(in: object), source != artworkSource || merged.artwork == nil && !merged.hasSameTrack(as: before) {
            fetchArtwork(from: source, for: merged)
        }
    }

    private func fetchArtwork(from url: URL, for track: PlaybackState) {
        artworkSource = url
        Task { [weak self] in
            guard let data = try? await ImageService.shared.fetchImageData(from: url) else { return }
            guard let self, let merged = self.stateBox.value.mergingArtwork(data, requestedFor: track) else { return }
            self.stateBox.value = merged
        }
    }

    // MARK: WebSocket

    private func connectSocket() {
        guard socket == nil, !isShutDown, isActive() else { return }
        Task { [weak self] in
            guard let self, let token = await self.authenticator.currentToken() else {
                self?.scheduleReconnect()
                return
            }
            guard !self.isShutDown, self.socket == nil else { return }
            var components = URLComponents(url: Self.baseURL, resolvingAgainstBaseURL: false)!
            components.scheme = components.scheme == "https" ? "wss" : "ws"
            components.path = "/api/v1/ws"
            let request = Self.authorizedRequest(to: components.url!, token: token)
            let task = self.session.webSocketTask(with: request)
            self.socket = task
            task.resume()
            self.receiveTask = Task { [weak self] in await self?.receiveLoop(task) }
        }
    }

    private func receiveLoop(_ task: URLSessionWebSocketTask) async {
        while !Task.isCancelled {
            do {
                let message = try await task.receive()
                if !socketConnected {
                    socketConnected = true
                    backoff.reset()
                    stopPolling()
                }
                let data: Data?
                switch message {
                case .string(let text): data = text.data(using: .utf8)
                case .data(let raw): data = raw
                @unknown default: data = nil
                }
                if let data, let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    apply(object)
                }
            } catch {
                break
            }
        }
        guard socket === task else { return }
        dropSocket()
        guard !isShutDown, isActive() else { return }
        startPolling()
        scheduleReconnect()
    }

    private func dropSocket() {
        receiveTask?.cancel()
        receiveTask = nil
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        socketConnected = false
    }

    private func scheduleReconnect() {
        guard !isShutDown, isActive() else { return }
        let delay = backoff.nextDelay()
        reconnectTask?.cancel()
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            if Task.isCancelled { return }
            self?.connectSocket()
        }
    }

    // MARK: REST

    private func request(_ method: String, _ path: String, body: [String: Any]? = nil) async -> Any? {
        guard let token = await authenticator.currentToken() else { return nil }
        let json = body.flatMap { try? JSONSerialization.data(withJSONObject: $0) }
        let request = Self.authorizedRequest(
            to: Self.baseURL.appending(path: "api/v1/\(path)"), token: token, method: method, json: json)
        guard let (data, response) = try? await session.data(for: request), let http = response as? HTTPURLResponse else { return nil }
        if http.statusCode == 401 || http.statusCode == 403 {
            await authenticator.invalidate()
            return nil
        }
        guard (200...299).contains(http.statusCode) else { return nil }
        return data.isEmpty ? NSNull() : (try? JSONSerialization.jsonObject(with: data)) ?? NSNull()
    }

    /// Every call to the server, REST or socket, carries the bearer token; a JSON body also sets its content type.
    nonisolated private static func authorizedRequest(
        to url: URL, token: String, method: String = "GET", json: Data? = nil
    ) -> URLRequest {
        var request = URLRequest(url: url)
        request.allHTTPHeaderFields = ["Authorization": "Bearer \(token)"]
        request.httpMethod = method
        if let json {
            request.httpBody = json
            request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    private func getJSON(_ path: String) async -> Any? { await request("GET", path) }

    /// Sends a command and, without a live socket, re-reads state shortly after.
    private func post(_ path: String, body: [String: Any]? = nil) async {
        _ = await request("POST", path, body: body)
        if !socketConnected {
            try? await Task.sleep(for: .milliseconds(100))
            await updatePlaybackInfo()
        }
    }

    // MARK: Commands

    func play() async { await post("play") }
    func pause() async { await post("pause") }
    func nextTrack() async { await post("next") }
    func previousTrack() async { await post("previous") }
    func seek(to time: Double) async { await post("seek-to", body: ["seconds": time]) }

    func togglePlay() async {
        guard isActive() else {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleID) {
                _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: .init())
            }
            return
        }
        await post("toggle-play")
    }

    func setVolume(_ level: Double) async {
        let percent = Int((min(1, max(0, level.isFinite ? level : 0)) * 100).rounded())
        await post("volume", body: ["volume": percent])
    }

    func toggleShuffle() async {
        let reply = await request("POST", "shuffle") as? [String: Any]
        var state = stateBox.value
        state.isShuffled = YouTubeMusicMapper.bool(reply?["state"]) ?? !state.isShuffled
        stateBox.value = state
    }

    func toggleRepeat() async {
        _ = await request("POST", "switch-repeat")
        var state = stateBox.value
        switch state.repeatMode {
        case .off: state.repeatMode = .all
        case .all: state.repeatMode = .one
        case .one: state.repeatMode = .off
        }
        stateBox.value = state
    }

    func setFavorite(_ favorite: Bool) async {
        guard stateBox.value.isFavorite != favorite else { return }
        _ = await request("POST", "like")
        var state = stateBox.value
        state.isFavorite = favorite
        stateBox.value = state
    }

    func shutdown() {
        isShutDown = true
        stopPolling()
        reconnectTask?.cancel()
        reconnectTask = nil
        dropSocket()
        let center = NSWorkspace.shared.notificationCenter
        if let launchObserver { center.removeObserver(launchObserver) }
        if let quitObserver { center.removeObserver(quitObserver) }
        launchObserver = nil
        quitObserver = nil
        session.invalidateAndCancel()
    }
}
