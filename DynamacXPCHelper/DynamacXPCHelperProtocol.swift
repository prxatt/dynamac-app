import Foundation

/// The wire contract between the sandboxed app and its unsandboxed helper service.
/// This file is compiled into both targets, so any change here applies to both sides.
@objc protocol DynamacXPCHelperProtocol {
    // Accessibility trust
    func isAccessibilityAuthorized(with reply: @escaping (Bool) -> Void)
    func requestAccessibilityAuthorization()
    func ensureAccessibilityAuthorization(_ promptIfNeeded: Bool, with reply: @escaping (Bool) -> Void)

    // Keyboard backlight
    func isKeyboardBrightnessAvailable(with reply: @escaping (Bool) -> Void)
    func currentKeyboardBrightness(with reply: @escaping (NSNumber?) -> Void)
    func setKeyboardBrightness(_ value: Float, with reply: @escaping (Bool) -> Void)

    // Built-in display
    func isScreenBrightnessAvailable(with reply: @escaping (Bool) -> Void)
    func currentScreenBrightness(with reply: @escaping (NSNumber?) -> Void)
    func setScreenBrightness(_ value: Float, with reply: @escaping (Bool) -> Void)

    // Agent status plumbing
    func isAgentMCPConfigured(with reply: @escaping (Bool) -> Void)
    func agentLIVEConnectionFlags(with reply: @escaping (Bool, Bool, Bool) -> Void)
    func installAgentMCP(_ bundledMCPDirectory: String, statusFilePath: String, with reply: @escaping (Bool, String) -> Void)
    func readAgentWindows(with reply: @escaping (String) -> Void)
    func readAgentStatusJSON(with reply: @escaping (String?) -> Void)
    /// Whether each named agent (claude, codex, cursor) is mid-turn, from its own session file. JSON by tool.
    func readAgentTranscriptActivity(_ kinds: [String], with reply: @escaping (String) -> Void)
    func readCodexAccountUsage(with reply: @escaping (String) -> Void)
    /// Opens an agent app (and a chat link, when given) through Launch Services, the way Terminal's `open` does.
    /// Only agent schemes and bundle ids are accepted. An empty url just brings the app forward.
    func openAgentLink(_ url: String, bundleID: String, with reply: @escaping (Bool) -> Void)
}
