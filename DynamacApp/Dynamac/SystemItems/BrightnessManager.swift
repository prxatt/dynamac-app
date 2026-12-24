import Foundation

/// Source of brightness values; the real one talks to the privileged helper.
protocol BrightnessProviding: Sendable {
    func read() async -> Float?
    func write(_ value: Float) async -> Bool
}

struct ScreenBrightnessProvider: BrightnessProviding {
    func read() async -> Float? { await XPCHelperClient.shared.currentScreenBrightness() }
    func write(_ value: Float) async -> Bool { await XPCHelperClient.shared.setScreenBrightness(value) }
}

struct KeyboardBacklightProvider: BrightnessProviding {
    func read() async -> Float? { await XPCHelperClient.shared.currentKeyboardBrightness() }
    func write(_ value: Float) async -> Bool { await XPCHelperClient.shared.setKeyboardBrightness(value) }
}

/// A level that the HUD briefly shows after it changes: the value itself lives on the conforming
/// type, this adds the shared "how long is the overlay up" rule.
protocol TransientLevel: AnyObject {
    var lastChangeAt: Date { get }
}

extension TransientLevel {
    /// Seconds the overlay stays up after the most recent change.
    var visibleDuration: TimeInterval { 1.2 }

    var shouldShowOverlay: Bool {
        Date().timeIntervalSince(lastChangeAt) < visibleDuration
    }
}

/// Screen brightness, read and written through the helper.
final class BrightnessManager: ObservableObject, TransientLevel {
    static let shared = BrightnessManager()

    @Published private(set) var rawBrightness: Float = 0
    @Published private(set) var animatedBrightness: Float = 0
    @Published private(set) var lastChangeAt: Date = Date.distantPast

    private let provider: BrightnessProviding

    init(provider: BrightnessProviding = ScreenBrightnessProvider()) {
        self.provider = provider
        refresh()
    }

    /// Reads the current value without marking it as a user-visible change.
    func refresh() {
        Task { [provider] in
            guard let value = await provider.read() else { return }
            await MainActor.run { self.publish(value, markChange: false) }
        }
    }

    @MainActor private func publish(_ value: Float, markChange: Bool) {
        let clamped = SystemLevelMath.clamp(value)
        rawBrightness = clamped
        animatedBrightness = clamped
        if markChange { lastChangeAt = Date() }
    }

    @MainActor func setRelative(delta: Float) {
        let fallback = rawBrightness
        Task { [provider] in
            let current = await provider.read() ?? fallback
            let target = SystemLevelMath.clamp(current + delta)
            if await provider.write(target) {
                await MainActor.run { self.publish(target, markChange: true) }
            } else {
                self.refresh()
            }
            await MainActor.run {
                DynamacViewCoordinator.shared.toggleSneakPeek(status: true, type: .brightness, value: CGFloat(target))
            }
        }
    }

    /// Slider-driven write; does not raise a HUD.
    func setAbsolute(value: Float) {
        let target = SystemLevelMath.clamp(value)
        Task { [provider] in
            if await provider.write(target) {
                await MainActor.run { self.publish(target, markChange: true) }
            } else {
                self.refresh()
            }
        }
    }
}
