import AppKit
import Foundation

/// Runs AppleScript source away from the main thread and refuses to wake apps that are not open.
enum AppleScriptHelper {
    enum ScriptFailure: LocalizedError {
        case couldNotCompile
        case failed(String)

        var errorDescription: String? {
            switch self {
            case .couldNotCompile: "The script could not be compiled."
            case .failed(let message): message
            }
        }
    }

    /// NSAppleScript is not thread safe, so every script goes through one serial queue.
    private static let queue = DispatchQueue(label: "app.dynamac.applescript", qos: .userInitiated)

    @discardableResult
    static func execute(_ source: String) async throws -> NSAppleEventDescriptor? {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<NSAppleEventDescriptor?, Error>) in
            queue.async {
                guard let script = NSAppleScript(source: source) else {
                    continuation.resume(throwing: ScriptFailure.couldNotCompile)
                    return
                }
                var errorInfo: NSDictionary?
                let result = script.executeAndReturnError(&errorInfo)
                if let errorInfo {
                    let message = errorInfo[NSAppleScript.errorMessage] as? String ?? "Unknown AppleScript error"
                    continuation.resume(throwing: ScriptFailure.failed(message))
                } else {
                    continuation.resume(returning: result)
                }
            }
        }
    }

    static func executeVoid(_ source: String) async throws {
        _ = try await execute(source)
    }

    static func isRunning(_ bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    /// Runs the script only when the target app is already open. Returns nil without touching the app otherwise.
    @discardableResult
    static func executeIfRunning(bundleID: String, _ source: String) async throws -> NSAppleEventDescriptor? {
        guard isRunning(bundleID) else { return nil }
        return try await execute(source)
    }
}
