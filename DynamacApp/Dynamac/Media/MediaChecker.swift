import Foundation

/// Asks the bundled adapter whether this macOS still lets it read the system Now Playing stream.
enum MediaChecker {
    enum CheckFailure: Error {
        case missingResources
        case timedOut
    }

    /// True when the adapter reports exit status 1, meaning the Now Playing route is blocked.
    /// Throws when the resources are missing, the launch fails or the check takes over 10 seconds.
    static func checkDeprecationStatus() async throws -> Bool {
        guard let scriptPath = Bundle.main.path(forResource: "mediaremote-adapter", ofType: "pl"),
              let clientPath = Bundle.main.path(forResource: "MediaRemoteAdapterTestClient", ofType: nil),
              let frameworkPath = Bundle.main.privateFrameworksPath.map({ $0 + "/MediaRemoteAdapter.framework" })
        else { throw CheckFailure.missingResources }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [scriptPath, frameworkPath, clientPath, "test"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        let status: Int32 = try await withCheckedThrowingContinuation { continuation in
            let gate = ResumeOnce(continuation)
            process.terminationHandler = { finished in gate.resume(.success(finished.terminationStatus)) }
            do {
                try process.run()
            } catch {
                gate.resume(.failure(error))
                return
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 10) {
                if process.isRunning { process.terminate() }
                gate.resume(.failure(CheckFailure.timedOut))
            }
        }
        return status == 1
    }

    /// A continuation may only be resumed once; the exit handler and the timeout both race for it.
    private final class ResumeOnce: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<Int32, Error>?

        init(_ continuation: CheckedContinuation<Int32, Error>) { self.continuation = continuation }

        func resume(_ result: Result<Int32, Error>) {
            lock.lock()
            let pending = continuation
            continuation = nil
            lock.unlock()
            pending?.resume(with: result)
        }
    }
}
