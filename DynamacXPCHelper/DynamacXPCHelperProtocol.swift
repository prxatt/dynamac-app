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
    func readCodexAccountUsage(with reply: @escaping (String) -> Void)
}
