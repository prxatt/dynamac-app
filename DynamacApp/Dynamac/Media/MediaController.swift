import Combine
import Foundation

/// One playback source. Everything runs on the main actor; slow work (AppleScript, network, pipes)
/// is awaited or hops back before touching state.
@MainActor
protocol MediaController: AnyObject {
    /// Emits the current state on subscribe, then every change.
    var playbackStatePublisher: AnyPublisher<PlaybackState, Never> { get }
    var supportsVolumeControl: Bool { get }
    var supportsFavorite: Bool { get }

    func play() async
    func pause() async
    func togglePlay() async
    func nextTrack() async
    func previousTrack() async
    func seek(to time: Double) async
    func toggleShuffle() async
    func toggleRepeat() async
    func setVolume(_ level: Double) async
    func setFavorite(_ favorite: Bool) async

    /// Whether the app behind this controller is running. Never launches anything.
    func isActive() -> Bool
    func updatePlaybackInfo() async
    /// Stops timers, tasks, sockets, observers and child processes. Safe to call twice.
    func shutdown()
}

/// Holds a controller's current state and publishes it only when it really changed.
@MainActor
final class PlaybackStateBox {
    private let subject: CurrentValueSubject<PlaybackState, Never>

    init(bundleIdentifier: String) {
        subject = CurrentValueSubject(PlaybackState(bundleIdentifier: bundleIdentifier))
    }

    var value: PlaybackState {
        get { subject.value }
        set { if newValue != subject.value { subject.send(newValue) } }
    }

    var publisher: AnyPublisher<PlaybackState, Never> { subject.eraseToAnyPublisher() }
}

extension MediaControllerType {
    var bundleIdentifier: String? {
        switch self {
        case .nowPlaying: nil
        case .appleMusic: "com.apple.Music"
        case .spotify: "com.spotify.client"
        case .youtubeMusic: "com.github.th-ch.youtube-music"
        }
    }
}
