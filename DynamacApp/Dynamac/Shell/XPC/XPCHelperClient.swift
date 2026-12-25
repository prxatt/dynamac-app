//
//  XPCHelperClient.swift
//  Dynamac — the app's side of the XPC helper.
//
//  The helper is an XPC service embedded in the app bundle. It performs the work
//  the sandboxed app cannot: accessibility trust, brightness through private
//  frameworks, and agent configuration and status reads.
//
//  Every call goes through `readHelper`, which gives the reply exactly-once
//  semantics and a 3 second deadline. A transport error yields the call's
//  "failure" value; a timeout yields its "timeout" value and drops the connection
//  so the next call reconnects.
//

import AsyncXPCConnection
import Foundation

final class XPCHelperClient: NSObject {
    nonisolated static let shared = XPCHelperClient()

    /// Used when the embedded service's bundle identifier cannot be read.
    private static let fallbackServiceName = "com.dynamac.xpchelper"

    private static func resolvedServiceName() -> String {
        let embeddedURL = Bundle.main.bundleURL
            .appendingPathComponent("Contents/XPCServices/DynamacXPCHelper.xpc", isDirectory: true)
        if let identifier = Bundle(url: embeddedURL)?.bundleIdentifier, !identifier.isEmpty {
            return identifier
        }
        return fallbackServiceName
    }

    @MainActor private var connection: NSXPCConnection?
    @MainActor private var remoteService: RemoteXPCService<DynamacXPCHelperProtocol>?
    @MainActor private var lastKnownAuthorization: Bool?
    @MainActor private var monitoringTask: Task<Void, Never>?


    // MARK: - Connection

    /// Connects lazily. Invalidation and interruption drop the cached connection so
    /// the next call builds a fresh one.
    @MainActor
    private func ensureRemoteService() -> RemoteXPCService<DynamacXPCHelperProtocol> {
        if let remoteService, connection != nil { return remoteService }

        let newConnection = NSXPCConnection(serviceName: Self.resolvedServiceName())
        let service = RemoteXPCService<DynamacXPCHelperProtocol>(
            connection: newConnection,
            remoteInterface: DynamacXPCHelperProtocol.self
        )
        newConnection.invalidationHandler = { [weak self, weak newConnection] in
            Task { @MainActor in self?.dropConnection(newConnection) }
        }
        newConnection.interruptionHandler = { [weak self, weak newConnection] in
            Task { @MainActor in self?.dropConnection(newConnection) }
        }
        newConnection.resume()

        connection = newConnection
        remoteService = service
        return service
    }

    /// Clears the cache, but only if `dropped` is still the current connection.
    @MainActor
    private func dropConnection(_ dropped: NSXPCConnection?) {
        guard dropped == nil || dropped === connection else { return }
        connection = nil
        remoteService = nil
    }

    // MARK: - Accessibility

    @MainActor
    func requestAccessibilityAuthorization() {
        _ = ensureRemoteService()
        let proxy = connection?.remoteObjectProxyWithErrorHandler { _ in } as? DynamacXPCHelperProtocol
        proxy?.requestAccessibilityAuthorization()
    }

    nonisolated func isAccessibilityAuthorized() async -> Bool {
        await readHelper(failure: false, timeout: false) { service, reply in
            service.isAccessibilityAuthorized(with: reply)
        }
    }

    nonisolated func ensureAccessibilityAuthorization(promptIfNeeded: Bool) async -> Bool {
        await readHelper(failure: false, timeout: false) { service, reply in
            service.ensureAccessibilityAuthorization(promptIfNeeded, with: reply)
        }
    }

    /// Polls the helper's trust and posts `.accessibilityAuthorizationChanged`
    /// (userInfo `["granted": Bool]`) whenever it changes.
    @MainActor
    func startMonitoringAccessibilityAuthorization(every interval: TimeInterval = 3.0) {
        monitoringTask?.cancel()
        monitoringTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let granted = await self.isAccessibilityAuthorized()
                if Task.isCancelled { return }
                self.recordAuthorization(granted)
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }

    @MainActor
    func stopMonitoringAccessibilityAuthorization() {
        monitoringTask?.cancel()
        monitoringTask = nil
    }

    @MainActor
    private func recordAuthorization(_ granted: Bool) {
        let previous = lastKnownAuthorization
        lastKnownAuthorization = granted
        guard previous != granted else { return }
        // The first sample only seeds the memory; it is not a change.
        guard previous != nil else { return }
        let change: [AnyHashable: Any] = ["granted": granted]
        NotificationCenter.default.post(
            name: .accessibilityAuthorizationChanged,
            object: nil, userInfo: change
        )
    }

    // MARK: - Brightness

    nonisolated func isKeyboardBrightnessAvailable() async -> Bool {
        await readHelper(failure: false, timeout: false) { service, reply in
            service.isKeyboardBrightnessAvailable(with: reply)
        }
    }

    nonisolated func currentKeyboardBrightness() async -> Float? {
        await readHelper(failure: nil, timeout: nil) { service, reply in
            service.currentKeyboardBrightness { reply($0?.floatValue) }
        }
    }

    nonisolated func setKeyboardBrightness(_ value: Float) async -> Bool {
        await readHelper(failure: false, timeout: false) { service, reply in
            service.setKeyboardBrightness(value, with: reply)
        }
    }

    nonisolated func isScreenBrightnessAvailable() async -> Bool {
        await readHelper(failure: false, timeout: false) { service, reply in
            service.isScreenBrightnessAvailable(with: reply)
        }
    }

    nonisolated func currentScreenBrightness() async -> Float? {
        await readHelper(failure: nil, timeout: nil) { service, reply in
            service.currentScreenBrightness { reply($0?.floatValue) }
        }
    }

    nonisolated func setScreenBrightness(_ value: Float) async -> Bool {
        await readHelper(failure: false, timeout: false) { service, reply in
            service.setScreenBrightness(value, with: reply)
        }
    }

    // MARK: - Agent reads

    /// Errors and deadlines share an exactly-once gate, so late XPC callbacks
    /// cannot resume a continuation twice. Only a true timeout invalidates here.
    @MainActor
    private func readHelper<Value: Sendable>(failure: Value, timeout: Value,
        send: (DynamacXPCHelperProtocol, @escaping @Sendable (Value) -> Void) -> Void
    ) async -> Value {
        _ = ensureRemoteService()
        guard let connection else { return failure }
        return await AgentReplyGate<Value>.read(fallback: timeout, onTimeout: { connection.invalidate() }) { reply in
            let proxy = connection.remoteObjectProxyWithErrorHandler { _ in reply(failure) } as? DynamacXPCHelperProtocol
            guard let proxy else { reply(failure); return }
            send(proxy, reply)
        }
    }

    @MainActor
    func readAgentWindows() async -> AgentWindowBridgePayload {
        await readHelper(failure: .init(status: .unavailable), timeout: .init(status: .timedOut)) { service, reply in
            service.readAgentWindows { json in
                reply(AgentWindowBridgePayload.decode(json) ?? .init(status: .unavailable))
            }
        }
    }

    // MARK: - Agent LIVE status (MCP setup)

    nonisolated func isAgentMCPConfigured() async -> Bool {
        await readHelper(failure: false, timeout: false) { service, reply in
            service.isAgentMCPConfigured(with: reply)
        }
    }

    nonisolated func agentLIVEConnectionFlags() async -> (cursor: Bool, claude: Bool, codex: Bool)? {
        await readHelper(failure: nil, timeout: nil) { service, reply in
            service.agentLIVEConnectionFlags { cursor, claude, codex in reply((cursor, claude, codex)) }
        }
    }

    @MainActor
    func readAgentStatusJSON() async -> String? {
        await readHelper(failure: nil, timeout: nil) { service, reply in
            service.readAgentStatusJSON(with: reply)
        }
    }

    @MainActor
    func readAgentTranscripts(_ kinds: [AgentTranscriptActivity.Kind]) async -> [AgentTranscriptActivity.Kind: [AgentTranscriptActivity.Reading]]? {
        let json: String? = await readHelper(failure: nil, timeout: nil) { service, reply in
            service.readAgentTranscriptActivity(kinds.map(\.rawValue)) { reply($0) }
        }
        return json.map(AgentTranscriptActivity.decode)
    }

    @MainActor
    func openAgentLink(_ url: URL?, bundleID: String) async -> Bool {
        await readHelper(failure: false, timeout: false) { service, reply in
            service.openAgentLink(url?.absoluteString ?? "", bundleID: bundleID) { reply($0) }
        }
    }

    @MainActor
    func readCodexAccountUsage() async -> CodexAccountUsagePayload {
        await readHelper(failure: .init(status: .unavailable), timeout: .init(status: .unavailable)) { service, reply in
            service.readCodexAccountUsage { json in
                reply(CodexAccountUsagePayload.decode(json) ?? .init(status: .unavailable))
            }
        }
    }

    /// Long running, so deliberately not behind the 3 second gate.
    nonisolated func installAgentMCP(bundledMCPDirectory: String, statusFilePath: String) async -> DynamacAgentMCPSetup.InstallResult {
        do {
            let service = await MainActor.run { ensureRemoteService() }
            let pair: (Bool, String) = try await service.withContinuation { service, continuation in
                service.installAgentMCP(bundledMCPDirectory, statusFilePath: statusFilePath) { ok, message in
                    continuation.resume(returning: (ok, message))
                }
            }
            return DynamacAgentMCPSetup.InstallResult(success: pair.0, message: pair.1)
        } catch {
            return DynamacAgentMCPSetup.InstallResult(success: false, message: error.localizedDescription)
        }
    }
}

extension Notification.Name {
    static let accessibilityAuthorizationChanged = Notification.Name("accessibilityAuthorizationChanged")
}
