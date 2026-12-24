import AppKit
import CoreAudio
import Foundation

/// Tracks the default output device's volume and mute state and can change them.
final class VolumeManager: NSObject, ObservableObject, TransientLevel {
    static let shared = VolumeManager()

    @Published private(set) var rawVolume: Float32 = 0
    @Published private(set) var isMuted = false
    @Published private(set) var lastChangeAt: Date = Date.distantPast

    private var observedDevice = AudioObjectID(kAudioObjectUnknown)
    private var deviceBlocks: [(AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
    private var systemBlock: AudioObjectPropertyListenerBlock?
    private var volumeBeforeMute: Float = 0.2
    private var hasPublishedOnce = false

    private static let systemObject = AudioObjectID(kAudioObjectSystemObject)

    private override init() {
        super.init()
        observeSystem()
        attachToDefaultDevice()
        refresh()
    }

    // MARK: Observation

    private func observeSystem() {
        var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.attachToDefaultDevice()
            self?.refresh()
        }
        systemBlock = block
        AudioObjectAddPropertyListenerBlock(Self.systemObject, &address, .main, block)
    }

    /// Moves volume and mute listeners onto whatever the current default output device is.
    private func attachToDefaultDevice() {
        let device = Self.defaultOutputDevice()
        guard device != observedDevice else { return }
        detachFromDevice()
        observedDevice = device
        guard device != kAudioObjectUnknown else { return }

        var selectors: [AudioObjectPropertyAddress] = (0...4).map {
            Self.address(kAudioDevicePropertyVolumeScalar, element: AudioObjectPropertyElement($0))
        }
        selectors.append(Self.address(kAudioDevicePropertyMute))
        for var address in selectors where AudioObjectHasProperty(device, &address) {
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.refresh() }
            if AudioObjectAddPropertyListenerBlock(device, &address, .main, block) == noErr {
                deviceBlocks.append((address, block))
            }
        }
    }

    private func detachFromDevice() {
        for (address, block) in deviceBlocks {
            var address = address
            AudioObjectRemovePropertyListenerBlock(observedDevice, &address, .main, block)
        }
        deviceBlocks.removeAll()
        observedDevice = AudioObjectID(kAudioObjectUnknown)
    }

    // MARK: Reading

    /// Re-reads the device state and publishes it. The first read never counts as a change.
    func refresh() {
        let volume = currentVolume() ?? 0
        let muted = currentMuted(volume: volume)
        let changed = abs(volume - rawVolume) > 0.0001 || muted != isMuted
        if changed {
            rawVolume = volume
            isMuted = muted
            if hasPublishedOnce { lastChangeAt = Date() }
        }
        hasPublishedOnce = true
    }

    private func currentVolume() -> Float? {
        let device = observedDevice
        guard device != kAudioObjectUnknown else { return nil }
        if let main = Self.readFloat(device, element: kAudioObjectPropertyElementMain) { return main }
        let channels = (1...4).compactMap { Self.readFloat(device, element: AudioObjectPropertyElement($0)) }
        guard !channels.isEmpty else { return nil }
        return channels.reduce(0, +) / Float(channels.count)
    }

    private var hasHardwareMute: Bool {
        guard observedDevice != kAudioObjectUnknown else { return false }
        var address = Self.address(kAudioDevicePropertyMute)
        return AudioObjectHasProperty(observedDevice, &address)
    }

    private func currentMuted(volume: Float) -> Bool {
        if hasHardwareMute {
            var address = Self.address(kAudioDevicePropertyMute)
            var value: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(observedDevice, &address, 0, nil, &size, &value) == noErr {
                return value != 0
            }
        }
        return volume <= 0.0001
    }

    // MARK: Writing

    @MainActor func increase(stepDivisor: Float = 1.0) {
        nudge(direction: 1, divisor: stepDivisor)
    }

    @MainActor func decrease(stepDivisor: Float = 1.0) {
        nudge(direction: -1, divisor: stepDivisor)
    }

    @MainActor private func nudge(direction: Float, divisor: Float) {
        refresh()
        if isMuted && direction > 0 { setHardwareMute(false) }
        let target = SystemLevelMath.stepped(from: rawVolume, direction: direction, divisor: divisor)
        applyAbsolute(target)
        showHUD(level: target)
    }

    @MainActor func toggleMuteAction() {
        refresh()
        if isMuted {
            if hasHardwareMute {
                setHardwareMute(false)
            } else {
                writeVolume(max(volumeBeforeMute, 0.05))
            }
        } else {
            if hasHardwareMute {
                setHardwareMute(true)
            } else {
                volumeBeforeMute = rawVolume > 0 ? rawVolume : volumeBeforeMute
                writeVolume(0)
            }
        }
        refresh()
        showHUD(level: isMuted ? 0 : rawVolume)
    }

    @MainActor func setAbsolute(_ value: Float32) {
        applyAbsolute(SystemLevelMath.clamp(value))
    }

    /// Applies a relative change without showing any overlay.
    func adjustRelative(delta: Float32) {
        refresh()
        applyAbsolute(SystemLevelMath.clamp(rawVolume + delta))
    }

    private func applyAbsolute(_ value: Float) {
        if isMuted && value > 0 { setHardwareMute(false) }
        writeVolume(value)
        if value == 0 && !isMuted { setHardwareMute(true) }
        refresh()
    }

    private func writeVolume(_ value: Float) {
        let device = observedDevice
        guard device != kAudioObjectUnknown else { return }
        if Self.writeFloat(device, element: kAudioObjectPropertyElementMain, value: value) { return }
        for channel in 1...4 {
            _ = Self.writeFloat(device, element: AudioObjectPropertyElement(channel), value: value)
        }
    }

    private func setHardwareMute(_ muted: Bool) {
        guard hasHardwareMute else { return }
        var address = Self.address(kAudioDevicePropertyMute)
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(observedDevice, &address, &settable) == noErr, settable.boolValue else { return }
        var value: UInt32 = muted ? 1 : 0
        AudioObjectSetPropertyData(observedDevice, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }

    @MainActor private func showHUD(level: Float) {
        DynamacViewCoordinator.shared.toggleSneakPeek(status: true, type: .volume, value: CGFloat(level))
    }

    // MARK: CoreAudio helpers

    private static func address(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput,
        element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    private static func defaultOutputDevice() -> AudioObjectID {
        var address = address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(systemObject, &address, 0, nil, &size, &device)
        return status == noErr ? device : AudioObjectID(kAudioObjectUnknown)
    }

    private static func readFloat(_ device: AudioObjectID, element: AudioObjectPropertyElement) -> Float? {
        var address = address(kAudioDevicePropertyVolumeScalar, element: element)
        guard AudioObjectHasProperty(device, &address) else { return nil }
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr,
              size == UInt32(MemoryLayout<Float32>.size) else { return nil }
        var value: Float32 = 0
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private static func writeFloat(_ device: AudioObjectID, element: AudioObjectPropertyElement, value: Float) -> Bool {
        var address = address(kAudioDevicePropertyVolumeScalar, element: element)
        guard AudioObjectHasProperty(device, &address) else { return false }
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(device, &address, &settable) == noErr, settable.boolValue else { return false }
        var scalar: Float32 = value
        return AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &scalar) == noErr
    }
}
