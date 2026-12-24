import Defaults
import SwiftUI

struct ConnectionSettings: View {
    @Default(.dynamacGlassStyle) private var glassStyle
    @Default(.claudeContextWindow) private var claudeWindow
    @ObservedObject private var access = DynamacAccessibilityMonitor.shared
    @State private var status: AgentLIVEConnectionStatus?
    @State private var installing = false
    @State private var message: String?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SettingsCard {
                    ForEach(AgentTool.allCases) { tool in
                        HStack(spacing: 12) {
                            Image(systemName: tool.symbolName)
                                .font(.system(size: 20)).foregroundStyle(tool == .codex && glassStyle != .liquidLight ? DynamacPalette.cobaltInkOnDark : AgentsBauhausStyle.brandColor(for: tool))
                                .frame(width: 32, height: 32)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(tool.rawValue).font(.system(size: 13, weight: .semibold))
                                Text(status == nil ? "Checking setup…" : status!.isConfigured(tool) ? "Setup ready" : "Setup needed")
                                    .font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: status?.isConfigured(tool) == true ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(status?.isConfigured(tool) == true ? Color.green : Color.secondary)
                                .accessibilityHidden(true)
                        }
                        .accessibilityElement(children: .combine)
                        if tool != AgentTool.allCases.last { Divider() }
                    }
                    Divider()
                    VStack(alignment: .leading, spacing: 6) {
                        Picker("Claude context window", selection: $claudeWindow) {
                            ForEach(ClaudeContextWindow.allCases, id: \.rawValue) { Text($0.label).tag($0.rawValue) }
                        }
                        Text("Claude Code does not tell DynaMac its window size. Automatic shows context left only once usage passes 200K, which proves the 1M window. Choose your window to see it sooner.")
                            .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Button(installing ? "Setting up…" : "Set up agents") {
                        Task {
                            installing = true
                            let result = await DynamacAgentMCPSetup.install()
                            message = result.message
                            status = await AgentLIVEConnect.refreshStatus()
                            installing = false
                        }
                    }
                    .buttonStyle(.borderedProminent).disabled(installing)
                    if let message { Text(message).font(.system(size: 11)).foregroundStyle(.secondary) }
                }
                SettingsCard {
                    HStack {
                        Label("Window access", systemImage: "accessibility")
                        Spacer()
                        Text(access.accessStatusLabel).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Text("Read supported agent window titles and context indicators. LIVE tasks use the agent connection.")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                    if !access.isTrusted {
                        Text(access.settingsHint).font(.system(size: 11)).foregroundStyle(.secondary)
                        HStack {
                            if access.canRequestAccessibility { Button("Open access settings…") { access.requestAccess() }
                                .buttonStyle(.bordered).tint(.primary)
                            }
                            Button("Check again") { access.recheckNow() }
                                .buttonStyle(.bordered).tint(.primary)
                        }
                    }
                }
            }
            .padding(.horizontal, 24).padding(.bottom, 24)
        }
        .task { status = await AgentLIVEConnect.refreshStatus() }
        .onAppear { access.refreshAfterReturningFromSettings() }
    }
}
