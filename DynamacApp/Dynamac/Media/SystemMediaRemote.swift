import Foundation

/// Command entry points of the private MediaRemote framework, looked up by name on first use so a
/// macOS release that removes them only disables commands instead of crashing.
enum SystemMediaRemote {
    enum Command: Int { case play = 0, pause = 1, togglePlayPause = 2, next = 4, previous = 5 }

    private typealias SendCommand = @convention(c) (Int, CFDictionary?) -> Bool
    private typealias SetDouble = @convention(c) (Double) -> Void
    private typealias SetInt = @convention(c) (Int) -> Void

    private static let bundle: CFBundle? = CFBundleCreate(
        kCFAllocatorDefault,
        URL(fileURLWithPath: "/System/Library/PrivateFrameworks/MediaRemote.framework") as CFURL)

    private static func symbol(_ name: String) -> UnsafeMutableRawPointer? {
        bundle.flatMap { CFBundleGetFunctionPointerForName($0, name as CFString) }
    }

    @discardableResult
    static func send(_ command: Command) -> Bool {
        guard let pointer = symbol("MRMediaRemoteSendCommand") else { return false }
        return unsafeBitCast(pointer, to: SendCommand.self)(command.rawValue, nil)
    }

    static func setElapsedTime(_ seconds: Double) {
        guard let pointer = symbol("MRMediaRemoteSetElapsedTime") else { return }
        unsafeBitCast(pointer, to: SetDouble.self)(seconds)
    }

    /// 1 = off, 3 = on.
    static func setShuffleMode(_ mode: Int) {
        guard let pointer = symbol("MRMediaRemoteSetShuffleMode") else { return }
        unsafeBitCast(pointer, to: SetInt.self)(mode)
    }

    /// 1 = off, 2 = one, 3 = all.
    static func setRepeatMode(_ mode: Int) {
        guard let pointer = symbol("MRMediaRemoteSetRepeatMode") else { return }
        unsafeBitCast(pointer, to: SetInt.self)(mode)
    }
}
