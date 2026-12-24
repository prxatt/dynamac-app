import AppKit
import AVFoundation

/// Plays a short bundled sound and keeps the player alive until the clip and an
/// optional extra hold have finished, since a released player stops mid-clip.
@MainActor
final class AudioPlayer {
    static let shared = AudioPlayer()

    private var player: AVAudioPlayer?
    private var fallbackSound: NSSound?
    private var retention: Task<Void, Never>?

    private init() {}

    /// With `loopQuietly` the clip repeats, softer after the first pass, until `stop` or `fadeOutAndStop` is called.
    func play(fileName: String, fileExtension: String, extraHoldSeconds: TimeInterval = 0, loopQuietly: Bool = false) {
        stop()
        guard let url = Bundle.main.url(forResource: fileName, withExtension: fileExtension) else { return }

        var clipLength: TimeInterval = 0
        if let candidate = try? AVAudioPlayer(contentsOf: url) {
            candidate.prepareToPlay()
            if loopQuietly { candidate.numberOfLoops = -1 }
            candidate.play()
            player = candidate
            clipLength = candidate.duration
        } else if let sound = NSSound(contentsOf: url, byReference: true) {
            sound.play()
            fallbackSound = sound
            clipLength = sound.duration
        } else {
            return
        }

        if loopQuietly, let looping = player {
            retention = Task {
                try? await Task.sleep(for: .seconds(max(1, clipLength - 1)))
                guard !Task.isCancelled else { return }
                looping.setVolume(0.55, fadeDuration: 1.5)
            }
            return
        }

        let hold = max(1, clipLength + max(0, extraHoldSeconds) + 0.35)
        retention = Task { [weak self] in
            try? await Task.sleep(for: .seconds(hold))
            guard !Task.isCancelled else { return }
            self?.release()
        }
    }

    /// Ends the clip softly, for when the thing it accompanied is done.
    func fadeOutAndStop(duration: TimeInterval = 0.9) {
        guard let current = player, current.isPlaying else { stop(); return }
        retention?.cancel()
        current.setVolume(0, fadeDuration: duration)
        retention = Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration + 0.1))
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    func stop() {
        retention?.cancel()
        retention = nil
        player?.stop()
        fallbackSound?.stop()
        release()
    }

    private func release() {
        player = nil
        fallbackSound = nil
    }
}
