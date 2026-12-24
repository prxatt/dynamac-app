import Defaults
import SwiftUI

/// Claude's 5-hour and weekly picture. Exact plan limits come only from Claude Code's terminal status line;
/// otherwise this Mac's own use is shown in plain words, since the plan limit itself is not shared.
struct ClaudeAccountUsageView: View {
    let usage: ClaudeAccountUsage?
    var local: ClaudeLocalUsage? = nil
    @Default(.dynamacGlassStyle) private var glassStyle

    private var brand: Color { AgentsBauhausStyle.brandColor(for: .claude) }
    private var ink: Color { DynamacChrome.primaryLabel(for: glassStyle) }
    private var secondary: Color { DynamacChrome.secondaryLabel(for: glassStyle) }

    /// Plain words for how heavy this stretch is for you.
    static func load(_ share: Double) -> String { share < 0.34 ? "Light" : share < 0.67 ? "Moderate" : "Heavy" }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { clock in
            VStack(alignment: .leading, spacing: 2) {
                if let usage, usage.isFresh(now: clock.date) {
                    if let window = usage.usable(usage.fiveHour, now: clock.date) {
                        row("5 hr", share: window.usedPercent / 100, value: "\(Int(window.remainingPercent.rounded()))% left", reset: window.resetsAt)
                    }
                    if let window = usage.usable(usage.sevenDay, now: clock.date) {
                        row("Weekly", share: window.usedPercent / 100, value: "\(Int(window.remainingPercent.rounded()))% left", reset: window.resetsAt)
                    }
                    if usage.isAged(now: clock.date) {
                        Text("As of \(usage.observedAt.formatted(date: .omitted, time: .shortened))").font(.system(size: 10)).foregroundStyle(secondary)
                    }
                } else if let local, local.isCurrent(now: clock.date) || local.hasWeek(now: clock.date) {
                    if local.isCurrent(now: clock.date) {
                        row("5 hr", share: local.complete ? local.shareOfPeak : nil, value: local.timeLeftText(now: clock.date) ?? "", reset: local.blockEnd, local: true)
                    }
                    if local.hasWeek(now: clock.date) {
                        row("Weekly", share: local.weekShareOfPeak, value: Self.load(local.weekShareOfPeak), reset: nil, local: true)
                    }
                    if !local.complete { Text("Counting your history…").font(.system(size: 10)).foregroundStyle(secondary) }
                } else {
                    Text("Limits not reported").font(.system(size: 10, weight: .medium)).foregroundStyle(secondary)
                        .help("Claude Code reports plan limits from its status line, in terminal sessions. The desktop app does not.")
                }
            }
        }
    }

    private func row(_ title: String, share: Double?, value: String, reset: Date?, local: Bool = false) -> some View {
        LedgerRow(label: title, share: share, value: value, color: brand, ink: ink, secondary: secondary)
            .help(local ? "Your Claude Code use on this Mac compared with your own busiest recent stretch. Not the plan limit, which Claude does not share with other apps."
                        : (reset.map { "Resets \($0.formatted(date: .abbreviated, time: .shortened))" } ?? "Reset time not reported"))
    }
}
