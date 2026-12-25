import ApplicationServices
import Foundation

/// Implements the helper protocol. Each connection gets its own instance, while the
/// hardware backends and readers are shared so their caches and throttles survive.
final class DynamacXPCHelper: NSObject, DynamacXPCHelperProtocol {
    private static let keyboard = KeyboardBrightnessBackend()
    private static let screen = ScreenBrightnessBackend()
    private static let windowReader = AgentWindowReader()
    private static let codexReader = CodexAccountUsageReader()

    // MARK: Accessibility

    func isAccessibilityAuthorized(with reply: @escaping (Bool) -> Void) {
        reply(AXIsProcessTrusted())
    }

    func requestAccessibilityAuthorization() {
        Self.showTrustPrompt()
    }

    func ensureAccessibilityAuthorization(_ promptIfNeeded: Bool, with reply: @escaping (Bool) -> Void) {
        let alreadyTrusted = AXIsProcessTrusted()
        if alreadyTrusted {
            reply(true)
            return
        }
        guard promptIfNeeded else {
            reply(false)
            return
        }
        Self.showTrustPrompt()
        // Give the system a moment to register a grant made straight from the prompt.
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.5) {
            reply(AXIsProcessTrusted())
        }
    }

    private static func showTrustPrompt() {
        let promptKey = "AXTrustedCheckOptionPrompt" as CFString
        _ = AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary)
    }

    // MARK: Keyboard backlight

    func isKeyboardBrightnessAvailable(with reply: @escaping (Bool) -> Void) {
        reply(Self.keyboard.isAvailable)
    }

    func currentKeyboardBrightness(with reply: @escaping (NSNumber?) -> Void) {
        reply(Self.keyboard.currentBrightness().map { NSNumber(value: $0) })
    }

    func setKeyboardBrightness(_ value: Float, with reply: @escaping (Bool) -> Void) {
        reply(Self.keyboard.setBrightness(value))
    }

    // MARK: Display

    func isScreenBrightnessAvailable(with reply: @escaping (Bool) -> Void) {
        reply(Self.screen.isAvailable)
    }

    func currentScreenBrightness(with reply: @escaping (NSNumber?) -> Void) {
        reply(Self.screen.currentBrightness().map { NSNumber(value: $0) })
    }

    func setScreenBrightness(_ value: Float, with reply: @escaping (Bool) -> Void) {
        reply(Self.screen.setBrightness(value))
    }

    // MARK: Agent plumbing

    func isAgentMCPConfigured(with reply: @escaping (Bool) -> Void) {
        reply(DynamacAgentMCPInstaller.isConfigured())
    }

    func agentLIVEConnectionFlags(with reply: @escaping (Bool, Bool, Bool) -> Void) {
        let flags = DynamacAgentMCPInstaller.connectionFlags()
        reply(flags.cursor, flags.claude, flags.codex)
    }

    func installAgentMCP(_ bundledMCPDirectory: String, statusFilePath: String, with reply: @escaping (Bool, String) -> Void) {
        let outcome = DynamacAgentMCPInstaller.install(bundledMCPDirectory: bundledMCPDirectory, statusFilePath: statusFilePath)
        reply(outcome.success, outcome.message)
    }

    func readAgentWindows(with reply: @escaping (String) -> Void) {
        Self.windowReader.read(reply: reply)
    }

    func readAgentStatusJSON(with reply: @escaping (String?) -> Void) {
        reply(DynamacAgentMCPInstaller.readAgentStatusJSON())
    }

    func readAgentTranscriptActivity(_ kinds: [String], with reply: @escaping (String) -> Void) {
        let wanted = kinds.compactMap(AgentTranscriptActivity.Kind.init(rawValue:))
        reply(AgentTranscriptActivity.encode(AgentTranscriptActivity.scanAll(kinds: wanted)))
    }

    func openAgentLink(_ url: String, bundleID: String, with reply: @escaping (Bool) -> Void) {
        let allowedSchemes: Set<String> = ["claude", "codex", "cursor"]
        let allowedBundles: Set<String> = ["com.anthropic.claudefordesktop", "com.anthropic.claude", "com.anthropic.Claude", "com.anthropic.claude-code",
            "com.anthropic.claudecode", "com.todesktop.230313mzl4w4u92", "com.cursor.Cursor", "com.cursor.cursor", "com.cursor.ide",
            "com.openai.codex", "com.openai.Codex", "com.openai.chatgpt.codex", "com.openai.chat", "com.openai.ChatGPT"]
        func run(_ arguments: [String]) -> Bool {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            process.arguments = arguments
            do {
                try process.run()
                process.waitUntilExit()
                return process.terminationStatus == 0
            } catch {
                return false
            }
        }
        guard allowedBundles.contains(bundleID) else { reply(false); return }
        var linked = true
        if !url.isEmpty {
            guard let parsed = URL(string: url), let scheme = parsed.scheme?.lowercased(), allowedSchemes.contains(scheme) else { reply(false); return }
            linked = run([parsed.absoluteString])
        }
        // A link to a chat the app does not know opens nothing and does not bring the app forward, so the app is
        // always brought forward too.
        let forward = run(["-b", bundleID])
        reply(linked && forward)
    }

    func readCodexAccountUsage(with reply: @escaping (String) -> Void) {
        Self.codexReader.read(reply: reply)
    }
}
