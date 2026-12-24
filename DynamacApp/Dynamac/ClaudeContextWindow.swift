import Foundation

/// Turns a measured token count into a context percentage only when the window size is known.
/// Claude Code's windows are 200K, or 1M for extended-context models. The transcript does not say
/// which, so by default a percentage appears only once usage proves the 1M window (past 200K).
/// The founder can state the window in Settings; nothing is guessed.
enum ClaudeContextWindow: String, CaseIterable, Sendable {
    case auto, k200, m1

    var label: String {
        switch self {
        case .auto: return "Automatic"
        case .k200: return "200K tokens"
        case .m1: return "1M tokens"
        }
    }

    func percentUsed(tokens: Int) -> Int? {
        guard tokens > 0 else { return nil }
        switch self {
        case .auto: return tokens > 200_000 ? min(100, tokens * 100 / 1_000_000) : nil
        case .k200: return tokens <= 200_000 ? tokens * 100 / 200_000 : nil
        case .m1: return min(100, tokens * 100 / 1_000_000)
        }
    }
}
