import Foundation

/// Keyboard backlight level, read and written through the helper.
/// On Macs without a backlight reads return nil and the value stays at 0.
final class KeyboardBacklightManager: ObservableObject, TransientLevel {
    static let shared = KeyboardBacklightManager()

    @Published private(set) var rawBrightness: Float = 0
    @Published private(set) var lastChangeAt: Date = Date.distantPast

    private let provider: BrightnessProviding

    init(provider: BrightnessProviding = KeyboardBacklightProvider()) {
        self.provider = provider
        refresh()
    }

    func refresh() {
        Task { [provider] in
            guard let value = await provider.read() else { return }
            await MainActor.run { self.rawBrightness = SystemLevelMath.clamp(value) }
        }
    }

    @MainActor func setRelative(delta: Float) {
        let fallback = rawBrightness
        Task { [provider] in
            let current = await provider.read() ?? fallback
            let target = SystemLevelMath.clamp(current + delta)
            if await provider.write(target) {
                await MainActor.run {
                    self.rawBrightness = target
                    self.lastChangeAt = Date()
                }
            } else {
                self.refresh()
            }
            await MainActor.run {
                DynamacViewCoordinator.shared.toggleSneakPeek(status: true, type: .backlight, value: CGFloat(target))
            }
        }
    }

    func setAbsolute(value: Float) {
        let target = SystemLevelMath.clamp(value)
        Task { [provider] in
            if await provider.write(target) {
                await MainActor.run {
                    self.rawBrightness = target
                    self.lastChangeAt = Date()
                }
            } else {
                self.refresh()
            }
        }
    }
}
