import AppKit
import Foundation
import Security
import Darwin

/// One official, signed app-server process while the visible usage panel is polling.
/// This client only initializes and reads account limits. It cannot spend or reset anything.
final class CodexAccountUsageReader: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.dynamac.codex-account")
    private var process: Process?
    private var input: FileHandle?
    private var output: FileHandle?
    private var buffer = Data()
    private var generation = UUID()
    private var initialized = false
    private var reading = false
    private var nextID = 1
    private var initID: Int?
    private var readID: Int?
    private var pending: [(String) -> Void] = []
    private var deadline: DispatchWorkItem?
    private var idle: DispatchWorkItem?
    private var cached = CodexAccountUsagePayload(status: .unavailable)
    private var lastFetch = Date.distantPast
    private var authStamp: String?

    private let executableProvider: () -> URL?
    private let authenticationStampProvider: () -> String

    init() {
        executableProvider = Self.executable
        authenticationStampProvider = Self.authenticationStamp
    }

    /// Internal test seam. The production initializer always verifies the official signed CLI.
    init(executableProvider: @escaping () -> URL?, authenticationStampProvider: @escaping () -> String) {
        self.executableProvider = executableProvider
        self.authenticationStampProvider = authenticationStampProvider
    }

    deinit {
        output?.readabilityHandler = nil
        try? input?.close()
        try? output?.close()
        if let child = process, child.isRunning {
            child.terminate()
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) {
                if child.isRunning { kill(child.processIdentifier, SIGKILL) }
            }
        }
    }

    func read(reply: @escaping (String) -> Void) {
        queue.async {
            // Only inspect file metadata. A sign-out/account switch must invalidate old readings.
            let stamp = self.authenticationStampProvider()
            if self.authStamp != stamp {
                self.stop()
                self.cached = .init(status: .unavailable); self.lastFetch = .distantPast
                if self.reading { self.finish(self.cached.json) }
                self.authStamp = stamp
            }
            self.armIdle()
            if self.cached.isFresh(), Date().timeIntervalSince(self.lastFetch) < 5 {
                reply(self.cached.json); return
            }
            guard self.pending.count < 8 else { reply(CodexAccountUsagePayload(status: .unavailable).json); return }
            self.pending.append(reply)
            guard !self.reading else { return }
            self.reading = true
            let deadline = DispatchWorkItem { [weak self] in self?.fail(.unavailable) }
            self.deadline = deadline
            self.queue.asyncAfter(deadline: .now() + (self.process == nil ? 8 : 4), execute: deadline)
            if self.process == nil { self.start() }
            else if self.initialized { self.requestLimits() }
        }
    }

    private func armIdle() {
        idle?.cancel()
        let token = generation
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.generation == token else { return }
            self.stop()
        }
        idle = item
        queue.asyncAfter(deadline: .now() + 180, execute: item)
    }

    private func start() {
        guard let executable = executableProvider() else { fail(.unavailable); return }
        let child = Process()
        let stdin = Pipe(), stdout = Pipe()
        child.executableURL = executable
        child.arguments = ["app-server"]
        child.standardInput = stdin
        child.standardOutput = stdout
        child.standardError = FileHandle.nullDevice
        child.currentDirectoryURL = FileManager.default.temporaryDirectory
        // Isolate DynaMac from optional shell-driven CLI telemetry callbacks.
        var environment = ProcessInfo.processInfo.environment
        environment.removeValue(forKey: "CODEX_THREAD_ID")
        child.environment = environment
        generation = UUID()
        let token = generation
        process = child
        input = stdin.fileHandleForWriting
        output = stdout.fileHandleForReading
        output?.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            self?.queue.async {
                guard let self, self.generation == token else { return }
                if data.isEmpty { self.fail(.unavailable) } else { self.receive(data) }
            }
        }
        child.terminationHandler = { [weak self] _ in
            self?.queue.async {
                guard let self, self.generation == token else { return }
                self.fail(.unavailable)
            }
        }
        do { try child.run() } catch { fail(.unavailable); return }
        armIdle()
        let id = allocateID(); initID = id
        send(["id": id, "method": "initialize", "params": ["clientInfo": ["name": "dynamac_usage", "title": "DynaMac usage", "version": "1.0"]]])
    }

    private func requestLimits() {
        let id = allocateID(); readID = id
        send(["id": id, "method": "account/rateLimits/read"])
    }
    private func allocateID() -> Int { defer { nextID += 1 }; return nextID }
    private func send(_ message: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: message), let input else { fail(.unavailable); return }
        do { try input.write(contentsOf: data + Data([10])) } catch { fail(.unavailable) }
    }
    private func receive(_ data: Data) {
        buffer.append(data)
        guard buffer.count <= 262_144 else { fail(.unavailable); return }
        while let end = buffer.firstIndex(of: 10) {
            let line = buffer.prefix(upTo: end)
            let row = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any]
            buffer.removeSubrange(...end)
            guard let row else { fail(.unavailable); return }
            if let method = row["method"] as? String {
                if method == "account/updated" {
                    // Retire this connection before an old-account reply can restore its limits.
                    fail(.unavailable)
                    return
                }
                if method == "account/rateLimits/updated" {
                    cached = .init(status: .unavailable); lastFetch = .distantPast
                }
                // No thread, login, attestation, token-refresh or spending requests are accepted.
                if let id = row["id"] {
                    send(["id": id, "error": ["code": -32601, "message": "DynaMac only reads usage"]])
                }
                continue
            }
            guard let id = row["id"] as? Int else { continue }
            if id == initID {
                guard row["error"] == nil, row["result"] != nil else { fail(.unavailable); return }
                initID = nil; initialized = true
                send(["method": "initialized", "params": [:] as [String: String]])
                requestLimits()
            } else if id == readID {
                readID = nil
                guard let result = row["result"] as? [String: Any] else {
                    let error = row["error"] as? [String: Any]
                    let message = (error?["message"] as? String ?? "").lowercased()
                    fail(["unauthorized", "authenticate", "sign in", "not logged"].contains(where: message.contains) ? .signInRequired : .unavailable)
                    return
                }
                cached = CodexAccountUsagePayload.fromAPI(result)
                lastFetch = Date()
                finish(cached.json)
            }
        }
    }
    private func finish(_ json: String) {
        deadline?.cancel(); deadline = nil; reading = false
        let replies = pending; pending.removeAll()
        replies.forEach { $0(json) }
    }
    private func fail(_ status: CodexAccountUsagePayload.Status) {
        stop()
        cached = .init(status: status); lastFetch = .distantPast
        finish(cached.json)
    }
    private func stop() {
        generation = UUID()
        initialized = false; initID = nil; readID = nil
        output?.readabilityHandler = nil
        try? input?.close(); try? output?.close()
        input = nil; output = nil; buffer.removeAll()
        if let child = process, child.isRunning {
            child.terminate()
            queue.asyncAfter(deadline: .now() + 0.5) {
                if child.isRunning { kill(child.processIdentifier, SIGKILL) }
            }
        }
        process = nil
    }

    private static func executable() -> URL? {
        for id in ["com.openai.codex", "com.openai.chat"] {
            guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { continue }
            for path in ["Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex", "Contents/Resources/codex"] {
                let url = app.appendingPathComponent(path)
                guard FileManager.default.isExecutableFile(atPath: url.path) else { continue }
                var code: SecStaticCode?
                var requirement: SecRequirement?
                // The official installed macOS CLI's publisher; never execute an arbitrary PATH binary.
                let rule = "anchor apple generic and certificate leaf[subject.OU] = \"2DC432GLL2\""
                guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code,
                      SecRequirementCreateWithString(rule as CFString, [], &requirement) == errSecSuccess,
                      SecStaticCodeCheckValidity(code, [], requirement) == errSecSuccess else { continue }
                return url
            }
        }
        return nil
    }

    private static func authenticationStamp() -> String {
        let root = ProcessInfo.processInfo.environment["CODEX_HOME"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex", isDirectory: true)
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: root.appendingPathComponent("auth.json").path) else { return "absent" }
        return "\(attributes[.modificationDate] ?? ""):\(attributes[.size] ?? ""):\(attributes[.systemFileNumber] ?? "")"
    }
}
