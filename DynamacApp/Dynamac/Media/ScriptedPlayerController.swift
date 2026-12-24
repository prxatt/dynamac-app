import AppKit
import Combine
import Foundation

/// Shared plumbing for players that are driven through AppleScript and nudged by a distributed notification.
/// Subclasses supply the app identity, the read script and the parsing of its answer.
@MainActor
class ScriptedPlayerController: MediaController {
    let bundleID: String
    let appName: String
    /// Delay before re-reading after a command, because the app reports stale state for a moment.
    let settleDelay: Duration

    let stateBox: PlaybackStateBox
    var playbackStatePublisher: AnyPublisher<PlaybackState, Never> { stateBox.publisher }
    var supportsVolumeControl: Bool { true }
    var supportsFavorite: Bool { false }

    private var notificationTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    private var resyncTask: Task<Void, Never>?
    private var isShutDown = false

    init(bundleID: String, appName: String, notificationName: String, settleDelay: Duration) {
        self.bundleID = bundleID
        self.appName = appName
        self.settleDelay = settleDelay
        stateBox = PlaybackStateBox(bundleIdentifier: bundleID)

        let name = Notification.Name(notificationName)
        notificationTask = Task { [weak self] in
            for await _ in DistributedNotificationCenter.default().notifications(named: name) {
                guard let self else { return }
                self.scheduleRefresh()
            }
        }
        scheduleRefresh()
        // The app's own position drifts from the extrapolated clock and is stale for a moment after a track change,
        // so while playing it is read again every few seconds. Lyrics follow this clock.
        resyncTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                guard let self, !self.isShutDown else { return }
                if self.stateBox.value.isPlaying { await self.updatePlaybackInfo() }
            }
        }
    }

    // MARK: Subclass hooks

    /// AppleScript source that returns the whole player snapshot as one list.
    func readScript() -> String { fatalError("override") }
    /// Turns the list into a state. Return nil when the list is too short to trust.
    func parse(_ items: [NSAppleEventDescriptor], previous: PlaybackState, now: Date) -> PlaybackState? { fatalError("override") }
    /// Called after every successful read, for follow-up work such as artwork.
    func didRead(_ state: PlaybackState) {}

    // MARK: Reading

    func isActive() -> Bool { AppleScriptHelper.isRunning(bundleID) }

    func updatePlaybackInfo() async {
        guard !isShutDown else { return }
        guard isActive() else {
            reset()
            return
        }
        let descriptor: NSAppleEventDescriptor?
        let started = Date()
        let before = stateBox.value
        do {
            descriptor = try await AppleScriptHelper.executeIfRunning(bundleID: bundleID, readScript())
        } catch {
            reset()
            return
        }
        guard !isShutDown, let descriptor, descriptor.numberOfItems > 0 else { return }
        let items = (1...descriptor.numberOfItems).compactMap { descriptor.atIndex($0) }
        // The position was sampled somewhere inside the script run: stamp the middle of it.
        let now = started.addingTimeInterval(Date().timeIntervalSince(started) / 2)
        guard let next = parse(items, previous: stateBox.value, now: now) else { return }
        stateBox.value = next
        didRead(next)
        // Right after a track change the player still reports the old position; read again shortly.
        if !before.hasSameTrack(as: next) {
            scheduleRefresh(after: .milliseconds(500))
        }
    }

    private func reset() {
        stateBox.value = PlaybackState(bundleIdentifier: bundleID)
    }

    /// Notifications can arrive in bursts; only the newest refresh is allowed to finish.
    func scheduleRefresh(after delay: Duration? = nil) {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            if let delay { try? await Task.sleep(for: delay) }
            guard !Task.isCancelled, let self else { return }
            await self.updatePlaybackInfo()
        }
    }

    // MARK: Commands

    /// Runs `statement` inside a `tell` block, only when the app is open, then re-reads after the settle delay.
    func command(_ statement: String) async {
        let script = "tell application id \"\(bundleID)\"\n\(statement)\nend tell"
        _ = try? await AppleScriptHelper.executeIfRunning(bundleID: bundleID, script)
        try? await Task.sleep(for: settleDelay)
        await updatePlaybackInfo()
    }

    func play() async { await command("play") }
    func pause() async { await command("pause") }
    func togglePlay() async { await command("playpause") }
    func nextTrack() async { await command("next track") }
    func previousTrack() async { await command("previous track") }
    func seek(to time: Double) async { await command("set player position to \(Self.number(time))") }
    func setVolume(_ level: Double) async {
        let percent = Int((min(1, max(0, level.isFinite ? level : 0)) * 100).rounded())
        await command("set sound volume to \(percent)")
    }
    func toggleShuffle() async { fatalError("override") }
    func toggleRepeat() async { fatalError("override") }
    func setFavorite(_ favorite: Bool) async {}

    func shutdown() {
        isShutDown = true
        notificationTask?.cancel()
        notificationTask = nil
        refreshTask?.cancel()
        refreshTask = nil
        resyncTask?.cancel()
        resyncTask = nil
    }

    // MARK: Helpers

    /// AppleScript wants a locale-independent decimal literal.
    static func number(_ value: Double) -> String {
        String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), value.isFinite ? value : 0)
    }
}

extension NSAppleEventDescriptor {
    /// Numbers come back as int, double or text depending on the app; text coercion covers all of them.
    var numericValue: Double? {
        stringValue.flatMap { Double($0.replacingOccurrences(of: ",", with: ".")) }
    }
}
