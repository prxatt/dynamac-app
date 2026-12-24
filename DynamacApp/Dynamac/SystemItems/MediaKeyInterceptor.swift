import AppKit
import ApplicationServices
import Defaults

/// Takes over the system media keys so Dynamac shows its own HUD instead of macOS's.
@MainActor
final class MediaKeyInterceptor {
    static let shared = MediaKeyInterceptor()

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var isStarting = false

    private init() {}

    // MARK: Authorization

    /// Asks the helper to raise the system Accessibility prompt.
    func requestAccessibilityAuthorization() {
        XPCHelperClient.shared.requestAccessibilityAuthorization()
    }

    /// True when the helper is trusted; with `promptIfNeeded` it may raise the system prompt first.
    func ensureAccessibilityAuthorization(promptIfNeeded: Bool = false) async -> Bool {
        if promptIfNeeded {
            return await XPCHelperClient.shared.ensureAccessibilityAuthorization(promptIfNeeded: true)
        }
        return await XPCHelperClient.shared.isAccessibilityAuthorized()
    }

    // MARK: Lifecycle

    func start(promptIfNeeded: Bool = false) async {
        guard tap == nil, !isStarting else { return }
        guard Defaults[.hudReplacement] else { stop(); return }
        isStarting = true
        defer { isStarting = false }

        guard await ensureAccessibilityAuthorization(promptIfNeeded: promptIfNeeded) else { return }
        // The setting may have flipped while we awaited the helper.
        guard tap == nil, Defaults[.hudReplacement] else { return }
        installTap()
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        source = nil
    }

    private func installTap() {
        let systemDefined: CGEventType = CGEventType(rawValue: 14) ?? .null
        let mask = CGEventMask(1) << CGEventMask(systemDefined.rawValue)
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let port = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: mediaKeyTapCallback,
            userInfo: context
        ) else { return }

        let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        tap = port
        source = runLoopSource
    }

    // MARK: Event handling

    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let passThrough = Unmanaged.passUnretained(event)

        // macOS disables taps that stall; turn ours back on.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return passThrough
        }

        guard type.rawValue == 14,
              let nsEvent = NSEvent(cgEvent: event),
              nsEvent.type == .systemDefined,
              nsEvent.subtype.rawValue == 8,
              let key = MediaKeyDecoder.keyDown(data1: nsEvent.data1)
        else {
            return passThrough
        }

        let flags = nsEvent.modifierFlags
        let modifiers = MediaKeyModifiers(
            option: flags.contains(.option),
            shift: flags.contains(.shift),
            command: flags.contains(.command)
        )
        perform(MediaKeyDecoder.action(for: key, modifiers: modifiers, optionKeyAction: Defaults[.optionKeyAction]), key: key)
        return nil
    }

    private func perform(_ action: MediaKeyAction, key: MediaKey) {
        switch action {
        case .swallowOnly:
            break
        case .toggleMute:
            VolumeManager.shared.toggleMuteAction()
        case .openSettings(let pane):
            if let url = pane.url { NSWorkspace.shared.open(url) }
        case .showHUD(let target):
            showCurrent(target)
        case .adjust(let target, let direction, let divisor):
            switch target {
            case .volume:
                if direction > 0 { VolumeManager.shared.increase(stepDivisor: divisor) }
                else { VolumeManager.shared.decrease(stepDivisor: divisor) }
                playFeedbackIfEnabled()
            case .brightness:
                BrightnessManager.shared.setRelative(delta: direction * SystemLevelMath.step(divisor: divisor))
            case .backlight:
                KeyboardBacklightManager.shared.setRelative(delta: direction * SystemLevelMath.step(divisor: divisor))
            }
        }
    }

    private func showCurrent(_ target: MediaKeyTarget) {
        let value: Float
        let type: SneakContentType
        switch target {
        case .volume:
            let manager = VolumeManager.shared
            value = manager.isMuted ? 0 : manager.rawVolume
            type = .volume
        case .brightness:
            value = BrightnessManager.shared.rawBrightness
            type = .brightness
        case .backlight:
            value = KeyboardBacklightManager.shared.rawBrightness
            type = .backlight
        }
        DynamacViewCoordinator.shared.toggleSneakPeek(status: true, type: type, value: CGFloat(value))
    }

    // MARK: Feedback blip

    private static let feedbackPath = "/System/Library/LoginPlugins/BezelServices.loginPlugin/Contents/Resources/volume.aiff"
    private var feedbackSound: NSSound?

    private func playFeedbackIfEnabled() {
        let flag = CFPreferencesCopyValue(
            "com.apple.sound.beep.feedback" as CFString,
            kCFPreferencesAnyApplication,
            kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost
        ) as? Int
        guard flag == 1, FileManager.default.fileExists(atPath: Self.feedbackPath) else { return }
        if feedbackSound == nil { feedbackSound = NSSound(contentsOfFile: Self.feedbackPath, byReference: true) }
        feedbackSound?.stop()
        feedbackSound?.play()
    }
}

/// C-convention tap callback. Runs on the main run loop, where the interceptor lives.
private func mediaKeyTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let interceptor = Unmanaged<MediaKeyInterceptor>.fromOpaque(refcon).takeUnretainedValue()
    return MainActor.assumeIsolated { interceptor.handle(type: type, event: event) }
}
