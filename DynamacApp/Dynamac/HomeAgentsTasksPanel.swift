//
//  HomeAgentsTasksPanel.swift
//  Agent preview deck — tabs per open IDE, connect/copy when LIVE MCP is missing.
//

import SwiftUI
import Defaults

struct HomeAgentsTasksPanel: View {
    @EnvironmentObject private var vm: DynamacViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var coordinator = DynamacViewCoordinator.shared
    @ObservedObject private var agents = AgentsStatusBoard.shared
    @ObservedObject private var axMonitor = DynamacAccessibilityMonitor.shared
    @Default(.dynamacGlassStyle) private var glassStyle
    @Default(.agentPreviewAllTabs) private var previewAllTabs
    @Default(.agentPreviewShowCursor) private var showCursor
    @Default(.agentPreviewShowClaude) private var showClaude
    @Default(.agentPreviewShowCodex) private var showCodex

    /// Nil until the first XPC/local probe returns — avoids a false “disconnected” flash.
    @State private var connection: AgentLIVEConnectionStatus?
    @State private var mcpSetupMessage: String?
    @State private var mcpInstalling = false
    @State private var copiedTool: AgentTool?
    /// Local mirror so the banner clears even if ObservedObject misses a publish.
    @State private var axTrusted = false
    @State private var hoveredTool: AgentTool?
    /// Starts from the last good reading, so the meters are there the moment the panel opens and refresh in place.
    @State private var accountUsage = CodexUsageMemory.last ?? CodexAccountUsagePayload(status: .loading)

    private var accountUsageActive: Bool {
        vm.notchState == .open && coordinator.currentView == .home && visibleTools.contains(.codex)
    }

    private let corner: CGFloat = 12

    private var agentRows: [AgentStatusSnapshot] {
        // Keep the account's sessions beside its allowance; preserve order within each tool.
        let rows = agents.displayAgents
        return rows.filter { $0.tool == .codex } + rows.filter { $0.tool != .codex }
    }

    private var visibleTools: [AgentTool] {
        AgentTool.allCases.filter { tool in agentRows.contains { $0.tool == tool } }
    }

    private var selectedAgent: AgentStatusSnapshot? {
        agentRows.first { $0.id == coordinator.agentContextSelection }
    }

    private func representative(_ tool: AgentTool) -> AgentStatusSnapshot? {
        if let selectedAgent, selectedAgent.tool == tool { return selectedAgent }
        let rows = agentRows.filter { $0.tool == tool }
        return rows.first { $0.state == .thinking } ?? rows.first { agents.hasUnviewedCompletion(for: $0) } ?? rows.first
    }

    private var disconnectedVisibleTools: [AgentTool] {
        guard let connection else { return [] }
        return AgentTool.allCases.filter { tool in
            tool.isPreviewEnabled && agents.displayAgents.contains(where: { $0.tool == tool }) && !connection.isConfigured(tool)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if selectedAgent == nil { headerRow }

            if let snap = selectedAgent {
                // A ledger for the selected agent: tabs, its chats, then what it has used.
                VStack(alignment: .leading, spacing: 0) {
                    toolTabs(selected: snap)
                    hairline
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 5) {
                            chatList(snap)
                            hairline
                            usageBlock(snap)
                        }.padding(.top, 5)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else if visibleTools.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "point.3.connected.trianglepath.dotted")
                        .font(.system(size: 24, weight: .light))
                    Text("Open an agent to connect.").font(.system(size: 11))
                }
                .foregroundStyle(DynamacChrome.secondaryLabel(for: glassStyle))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                agentList
            }

            if !disconnectedVisibleTools.isEmpty { connectionCards }

            if let mcpSetupMessage {
                Text(mcpSetupMessage)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            if selectedAgent != nil { optionsButton.padding(.top, 4).padding(.trailing, 6) }
        }
        .background(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(DynamacChrome.cardFill(for: glassStyle))
        )
        .overlay(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(DynamacChrome.cardStroke(for: glassStyle), lineWidth: 0.5)
        )
        .onAppear {
            axTrusted = axMonitor.isTrusted
            axMonitor.refreshAfterReturningFromSettings()
            axTrusted = axMonitor.isTrusted
            agents.startPolling(interval: 1.5)
            Task { await refreshConnection() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .dynamacAccessibilityTrustDidChange)) { note in
            if let trusted = note.userInfo?["trusted"] as? Bool {
                axTrusted = trusted
            } else {
                axTrusted = axMonitor.isTrusted
            }
            agents.refresh(force: true)
        }
        .onChange(of: axMonitor.isTrusted) { _, trusted in
            axTrusted = trusted
            if trusted { agents.refresh(force: true) }
        }
        .onDisappear {
            coordinator.agentContextSelection = nil
            hoveredTool = nil
        }
        .onChange(of: agentRows.map(\.id)) { _, ids in
            if let selected = coordinator.agentContextSelection, !ids.contains(selected) {
                coordinator.agentContextSelection = nil
            }
            if let hoveredTool, !visibleTools.contains(hoveredTool) { self.hoveredTool = nil }
        }
        .onChange(of: showCursor) { _, _ in agents.refresh(force: true) }
        .onChange(of: showClaude) { _, _ in agents.refresh(force: true) }
        .onChange(of: showCodex) { _, _ in agents.refresh(force: true) }
        .onChange(of: previewAllTabs) { _, _ in agents.refresh(force: true) }
        .task(id: accountUsageActive) {
            guard accountUsageActive else { return }
            while !Task.isCancelled {
                let next = await XPCHelperClient.shared.readCodexAccountUsage()
                guard !Task.isCancelled else { return }
                // A slow or failed read never replaces a good one: the meters update in place, they do not blink.
                if next.isDisplayable() || next.status == .signInRequired || !accountUsage.isDisplayable() { accountUsage = next }
                if next.isDisplayable() { CodexUsageMemory.last = next }
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            }
        }
    }

    // MARK: - Header / filters

    @Default(.nowPlayingOnly) private var nowPlayingOnly
    @Default(.agentsAlwaysVisible) private var agentsAlwaysVisible

    /// Hide this panel so Now Playing fills the card; the agents shrink to orbs beside Settings.
    private var nowPlayingOnlyButton: some View {
        AgentsPaneButton { withAnimation(.smooth(duration: 0.3)) { nowPlayingOnly = true } }
    }

    /// One control beside the agents: give Now Playing the whole card. Filters live in Settings.
    private var optionsButton: some View {
        Group { if !agentsAlwaysVisible { nowPlayingOnlyButton } }
    }
    private var headerRow: some View {
        HStack(spacing: 5) {
            if !axTrusted && axMonitor.canRequestAccessibility {
                accessibilityNeedsIcon
            }
            Text("Agents")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(DynamacChrome.primaryLabel(for: glassStyle))
            Spacer(minLength: 0)
            optionsButton
        }
    }

    /// Incomplete Accessibility — colored mark + ! only (no banner copy).
    private var accessibilityNeedsIcon: some View {
        Button {
            axMonitor.requestAccess(force: true)
        } label: {
            ZStack {
                Circle()
                    .fill(Color.orange.opacity(0.95))
                    .frame(width: 18, height: 18)
                Text("!")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Connect DynaMac")
        .help("DynaMac access needed for window reading")
    }

    private var agentFilterChips: some View {
        HStack(spacing: 4) {
            filterChip("All", selected: showCursor && showClaude && showCodex) {
                showCursor = true
                showClaude = true
                showCodex = true
            }
            ForEach(AgentTool.allCases) { tool in
                filterChip(tool.rawValue, selected: tool.isPreviewEnabled) {
                    togglePreview(for: tool)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func togglePreview(for tool: AgentTool) {
        switch tool {
        case .cursor:
            if showCursor && !showClaude && !showCodex { return } // keep at least one
            showCursor.toggle()
        case .claude:
            if showClaude && !showCursor && !showCodex { return }
            showClaude.toggle()
        case .codex:
            if showCodex && !showCursor && !showClaude { return }
            showCodex.toggle()
        }
    }

    private func filterChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: selected ? .bold : .medium, design: .rounded))
                .foregroundStyle(selected ? .white : .secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    Capsule().fill(selected ? DynamacPalette.cobalt : Color.primary.opacity(0.08))
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Connect cards

    private var connectionCards: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(disconnectedVisibleTools) { tool in
                HStack(spacing: 6) {
                    Image(systemName: tool.symbolName)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(AgentsBauhausStyle.brandColor(for: tool))
                    Text("\(tool.rawValue) not connected")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Button {
                        Task { await connectLIVE(for: tool) }
                    } label: {
                        Text(mcpInstalling ? "…" : "Connect")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(AgentsBauhausStyle.brandColor(for: tool)))
                    }
                    .buttonStyle(.plain)
                    .disabled(mcpInstalling)

                    Button {
                        _ = AgentLIVEConnect.copyPastePrompt(for: tool)
                        copiedTool = tool
                        mcpSetupMessage = "Copied \(tool.rawValue) connect prompt — paste it into that agent."
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                            if copiedTool == tool { copiedTool = nil }
                        }
                    } label: {
                        Text(copiedTool == tool ? "Copied" : "Copy")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary.opacity(0.85))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.primary.opacity(0.1)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Inline agent deck

    private var agentList: some View {
        VStack(spacing: 0) {
            ForEach(visibleTools) { tool in
                if let snap = representative(tool) {
                    HStack(alignment: .center, spacing: 10) {
                        AgentOrbButton(snap: snap, size: visibleTools.count == 1 ? 46 : 36,
                                       accountUsage: tool == .codex ? accountUsage : nil) {
                            toggleContext(for: snap)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(tool.rawValue)
                                    .font(.system(size: 12, weight: .semibold))
                                Spacer(minLength: 0)
                                Text(agents.hasUnviewedCompletion(for: snap) && snap.state != .thinking ? "Result ready" : snap.state.label)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(DynamacChrome.secondaryLabel(for: glassStyle))
                                    .lineLimit(1)
                            }
                            Text(resolvedWork(for: snap).isEmpty ? "Ready for your next task" : resolvedWork(for: snap))
                                .font(.system(size: 10)).lineLimit(2)
                                .foregroundStyle(DynamacChrome.secondaryLabel(for: glassStyle))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        // The whole text block opens the agent: its app comes forward, on this chat when it can.
                        .contentShape(Rectangle())
                        .onTapGesture { AgentSessionOpener.open(snap) }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint("Opens \(tool.rawValue)")
                        .help("Open \(tool.rawValue)")
                    }
                    .foregroundStyle(DynamacChrome.primaryLabel(for: glassStyle))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .onHover { inside in
                        if inside { hoveredTool = tool }
                        else if hoveredTool == tool { hoveredTool = nil }
                    }
                    .id(tool)
                    if tool != visibleTools.last {
                        Rectangle().fill(DynamacChrome.cardStroke(for: glassStyle)).frame(height: 0.5)
                            .padding(.leading, 49).accessibilityHidden(true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var hairline: some View {
        Rectangle().fill(DynamacChrome.secondaryLabel(for: glassStyle).opacity(0.28)).frame(height: 0.5)
    }

    /// The agents as tabs: a living orb and a name, with the selected one underlined in its own color.
    private func toolTabs(selected snap: AgentStatusSnapshot) -> some View {
        HStack(alignment: .bottom, spacing: 12) {
            ForEach(visibleTools) { tool in
                if let rep = representative(tool) {
                    let isSelected = tool == snap.tool
                    let brand = AgentsBauhausStyle.brandColor(for: tool)
                    Button {
                        if isSelected { toggleContext(for: rep) } else { selectContext(rep) }
                    } label: {
                        VStack(spacing: 4) {
                            HStack(spacing: 5) {
                                AgentFluidOrb(color: brand, working: rep.state == .thinking, unread: agents.hasUnviewedCompletion(for: rep),
                                              attention: rep.state == .needsYou, size: 20, accountUsage: tool == .codex ? accountUsage : nil)
                                Text(tool.rawValue).font(.system(size: 12, weight: isSelected ? .bold : .medium))
                                    .lineLimit(1).fixedSize()
                            }
                            Rectangle().fill(isSelected ? brand : .clear).frame(height: 1.5)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(isSelected ? DynamacChrome.primaryLabel(for: glassStyle) : DynamacChrome.secondaryLabel(for: glassStyle))
                    .accessibilityLabel("\(tool.rawValue), \(stateText(rep))")
                    .accessibilityHint(isSelected ? "Return to the overview" : "Show \(tool.rawValue)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: isSelected)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.trailing, 52)
    }

    /// Every chat of this agent on its own line: a state you can tell by shape, its task in whole words, how long ago.
    private func chatList(_ snap: AgentStatusSnapshot) -> some View {
        let sessions = Array(agentRows.filter { $0.tool == snap.tool }.prefix(4))
        return VStack(alignment: .leading, spacing: 1) {
            ForEach(Array(sessions.enumerated()), id: \.element.id) { _, session in
                let isSelected = session.id == snap.id
                Button { selectContext(session); AgentSessionOpener.open(session) } label: {
                    HStack(spacing: 8) {
                        AgentStateGlyph(kind: glyphKind(session))
                        Text(DynamacTextSanitize.truncateAtWordBoundary(taskText(session), maxChars: 30, ellipsis: true))
                            .font(.system(size: 11, weight: isSelected ? .semibold : .regular)).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(agoText(session)).font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(DynamacChrome.secondaryLabel(for: glassStyle))
                        Image(systemName: "arrow.up.forward.app").font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(DynamacChrome.secondaryLabel(for: glassStyle)).opacity(isSelected ? 0.9 : 0.5)
                    }
                    .padding(.vertical, 4).padding(.horizontal, 6)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(DynamacChrome.primaryLabel(for: glassStyle).opacity(isSelected ? 0.09 : 0)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(DynamacChrome.primaryLabel(for: glassStyle))
                .accessibilityLabel("\(taskText(session)), \(stateText(session)), \(agoText(session))")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityHint("Opens this chat in \(session.tool.rawValue)")
                .help("Open this chat in \(session.tool.rawValue)")
            }
        }
    }

    private func usageBlock(_ snap: AgentStatusSnapshot) -> some View {
        let brand = AgentsBauhausStyle.brandColor(for: snap.tool)
        let ink = DynamacChrome.primaryLabel(for: glassStyle)
        let muted = DynamacChrome.secondaryLabel(for: glassStyle)
        return VStack(alignment: .leading, spacing: 2) {
            if let usage = agents.usage(for: snap) {
                LedgerRow(label: "Context", share: usage.percentUsed.map { Double($0) / 100 },
                          value: usage.percentUsed.map { "\($0)% used" } ?? usage.headline, color: brand, ink: ink, secondary: muted)
                    .help("Measured from this chat's last request")
            }
            if snap.tool == .codex {
                CodexAccountUsageView(usage: accountUsage)
            } else if snap.tool == .claude {
                ClaudeAccountUsageView(usage: AgentStatusBridge.claudeAccountUsage, local: AgentStatusBridge.claudeLocalUsage)
            }
        }
    }

    private func taskText(_ snap: AgentStatusSnapshot) -> String {
        let work = resolvedWork(for: snap)
        return work.isEmpty ? "Ready for your next task" : work
    }

    private func glyphKind(_ snap: AgentStatusSnapshot) -> AgentStateGlyph.Kind {
        switch snap.state {
        case .thinking: return .working
        case .needsYou: return .needsYou
        case .idle: return agents.hasUnviewedCompletion(for: snap) ? .finished : .ready
        case .stale, .offline: return .stale
        }
    }

    private func agoText(_ snap: AgentStatusSnapshot) -> String {
        guard let key = snap.sessionStorageKey, let updated = AgentStatusBridge.session(forStorageKey: key)?.updatedAt else { return "" }
        let seconds = max(0, Date().timeIntervalSince(updated))
        if seconds < 60 { return "now" }
        return seconds < 3600 ? "\(Int(seconds / 60))m" : "\(Int(seconds / 3600))h"
    }

    private func stateText(_ snap: AgentStatusSnapshot) -> String {
        switch snap.state {
        case .thinking: return "Working"
        case .needsYou: return "Needs you"
        case .idle: return agents.hasUnviewedCompletion(for: snap) ? "Finished" : "Ready"
        case .stale: return "Status stale"
        case .offline: return "Off"
        }
    }

    private func chipColor(_ snap: AgentStatusSnapshot) -> Color {
        switch snap.state {
        case .thinking: return Color(red: 0.4, green: 0.8, blue: 1)
        case .needsYou: return DynamacPalette.sunshine
        case .idle: return agents.hasUnviewedCompletion(for: snap) ? Color(red: 0.55, green: 0.92, blue: 0.7) : .secondary
        case .stale, .offline: return .secondary
        }
    }

    private func selectContext(_ snap: AgentStatusSnapshot?) {
        coordinator.agentContextSelection = snap?.id
    }

    private func toggleContext(for snap: AgentStatusSnapshot) {
        let selectedTool = agentRows.first { $0.id == coordinator.agentContextSelection }?.tool
        coordinator.agentContextSelection = selectedTool == snap.tool ? nil : snap.id
    }

    private func resolvedWork(for snap: AgentStatusSnapshot) -> String {
        if let line = agents.liveWorkLine(for: snap), !line.isEmpty {
            return line
        }
        if snap.state == .idle, !axTrusted {
            return ""
        }
        return snap.displayWorkLine(accessibilityTrusted: axTrusted)
    }

    private func stateColor(_ state: AgentRunState) -> Color {
        switch state {
        case .offline, .stale: return .secondary
        case .idle: return .green.opacity(0.85)
        case .thinking: return .cyan.opacity(0.95)
        case .needsYou: return .orange.opacity(0.95)
        }
    }

    // MARK: - Actions

    private func refreshConnection() async {
        let next = await AgentLIVEConnect.refreshStatus()
        await MainActor.run {
            connection = next
        }
    }

    private func connectLIVE(for tool: AgentTool) async {
        await MainActor.run {
            mcpInstalling = true
            mcpSetupMessage = nil
        }
        let result = await DynamacAgentMCPSetup.install()
        await MainActor.run {
            mcpInstalling = false
        }
        await refreshConnection()
        await MainActor.run {
            if result.success {
                mcpSetupMessage = "\(tool.rawValue) wired. Quit and reopen \(tool.rawValue) once, then paste Copy if it still doesn’t report."
                agents.refresh(force: true)
            } else {
                mcpSetupMessage = result.message
            }
        }
    }
}


/// The last good Codex allowance reading. Reading it means starting a helper process, which takes a moment the
/// first time; this lets the panel show something true straight away.
@MainActor
enum CodexUsageMemory {
    static var last: CodexAccountUsagePayload?
}
