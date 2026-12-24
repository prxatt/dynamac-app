import Foundation

private final class Source: @unchecked Sendable {
    private let lock = NSLock()
    private var mode: String
    private var stamp = "account-a"
    private var launches = 0
    private let root: URL
    init(root: URL, mode: String) { self.root = root; self.mode = mode }
    func executable() -> URL? {
        lock.lock(); defer { lock.unlock() }
        launches += 1
        return root.appendingPathComponent("\(mode).py")
    }
    func authentication() -> String { lock.lock(); defer { lock.unlock() }; return stamp }
    func change(mode: String, account: String? = nil) {
        lock.lock(); defer { lock.unlock() }; self.mode = mode
        if let account { stamp = account }
    }
    func launchCount() -> Int { lock.lock(); defer { lock.unlock() }; return launches }
    func reader() -> CodexAccountUsageReader {
        CodexAccountUsageReader(executableProvider: { self.executable() }, authenticationStampProvider: { self.authentication() })
    }
}

private func read(_ reader: CodexAccountUsageReader) async -> CodexAccountUsagePayload? {
    await withCheckedContinuation { continuation in
        reader.read { continuation.resume(returning: CodexAccountUsagePayload.decode($0)) }
    }
}
private func require(_ condition: Bool, _ message: String) {
    if !condition { print("FAIL: \(message)"); exit(1) }
}

@main struct Regression {
    static func main() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        do {
            let source = Source(root: root, mode: "account-switch"), reader = source.reader()
            let switched = await read(reader)
            require(switched?.status == .unavailable, "An account-change notification must reject the old in-flight limits; got \(switched?.status.rawValue ?? "nil")")
            source.change(mode: "normal")
            let recovered = await read(reader)
            require(recovered?.fiveHour?.usedPercent == 11, "Fresh reads must recover after the identity change")
        }
        print("PASS: account-change notification rejects an old reply and reconnects")
        do {
            let source = Source(root: root, mode: "normal"), reader = source.reader()
            let first = await read(reader), cached = await read(reader)
            require(first?.fiveHour?.usedPercent == 11 && cached == first && source.launchCount() == 1, "Fresh readings reuse the bounded cache and one child")
        }
        print("PASS: bounded cache reuses one app-server")
        do {
            let source = Source(root: root, mode: "timeout"), reader = source.reader()
            let began = Date()
            async let first = read(reader)
            async let second = read(reader)
            let values = await [first, second]
            require(values.allSatisfy { $0?.status == .unavailable } && Date().timeIntervalSince(began) < 4, "Coalesced missing replies must time out once per caller")
            require(source.launchCount() == 1, "Overlapping reads must share their request process")
            source.change(mode: "normal")
            let recovered = await read(reader)
            require(recovered?.fiveHour?.usedPercent == 11, "A timeout must not prevent reconnection")
        }
        print("PASS: overlapping reads time out and recover")
        do {
            let source = Source(root: root, mode: "malformed"), reader = source.reader()
            let invalid = await read(reader)
            require(invalid?.status == .unavailable, "Malformed output must fail closed")
            source.change(mode: "normal")
            let recovered = await read(reader)
            require(recovered?.fiveHour?.usedPercent == 11, "Malformed output must not poison future reads")
        }
        print("PASS: malformed output recovers")
        do {
            let source = Source(root: root, mode: "delayed"), reader = source.reader()
            async let previous = read(reader)
            try await Task.sleep(for: .milliseconds(100))
            source.change(mode: "normal", account: "account-b")
            let current = await read(reader), old = await previous
            require(old?.status == .unavailable && current?.fiveHour?.usedPercent == 11, "Auth metadata changes must cancel old callers and select the new identity")
            try await Task.sleep(for: .milliseconds(600))
            let final = await read(reader)
            require(final?.fiveHour?.usedPercent == 11, "An old process must not overwrite the new cache")
        }
        print("PASS: authentication changes invalidate pending reads")
    }
}
