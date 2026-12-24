import SwiftUI

/// A quiet, inline disclosure control. The parent owns the revealed content.
struct AgentOrbButton: View {
    let snap: AgentStatusSnapshot
    var size: CGFloat = 24
    var selected = false
    var accountUsage: CodexAccountUsagePayload? = nil
    var showsName = false
    /// A short state word under the name (Working, Finished…), so each orb says what it is doing.
    var stateText: String? = nil
    var stateColor: Color = .secondary
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var agents = AgentsStatusBoard.shared
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
            AgentFluidOrb(color: AgentsBauhausStyle.brandColor(for: snap.tool), working: snap.state == .thinking,
                          unread: agents.hasUnviewedCompletion(for: snap.tool), attention: snap.state == .needsYou,
                          size: size, accountUsage: accountUsage)
                .scaleEffect(hovered && !reduceMotion ? 1.08 : 1)
                .padding(3)
                .background(Circle().fill(selected ? AgentsBauhausStyle.brandColor(for: snap.tool).opacity(0.12) : .clear))
                if showsName {
                    VStack(spacing: 0) {
                        Text(snap.tool.rawValue).font(.system(size: 11, weight: .bold))
                        if let stateText {
                            Text(stateText).font(.system(size: 10, weight: .semibold)).foregroundStyle(stateColor)
                        }
                    }
                }
            }
            .frame(minWidth: showsName ? 44 : nil, minHeight: showsName ? 44 : nil)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: hovered)
        .transaction { $0.disablesAnimations = false }
        .accessibilityLabel("\(snap.tool.rawValue) agent, \(agents.hasUnviewedCompletion(for: snap.tool) ? "Result ready" : snap.state.label)")
        .accessibilityValue([selected ? "Context shown" : "Context hidden", allowanceLabel].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityHint(selected ? "Hide context" : "Show context inline")
        .help([selected ? "Hide context" : "Show context", allowanceLabel].filter { !$0.isEmpty }.joined(separator: " · "))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var allowanceLabel: String {
        if accountUsage?.hasReachedLimit() == true { return "Codex allowance reached" }
        guard let remaining = accountUsage?.fiveHourRemainingFraction() else { return "" }
        return "5 hr: \((remaining * 100).formatted(.number.precision(.fractionLength(0))))% remaining"
    }
}
