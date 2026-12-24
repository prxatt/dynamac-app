import AppKit
import Defaults
import SwiftUI

/// Sets up and repairs the connection that lets agents report LIVE status.
struct LiveStatusGroup: View {
    @Default(.dynamacGlassStyle) private var style
    @State private var configured: Bool?
    @State private var status: AgentLIVEConnectionStatus?
    @State private var working = false
    @State private var message: String?
    @State private var copiedTool: AgentTool?

    private var setupPath: String {
        DynamacStorage.realUserHomeURL.appendingPathComponent(".dynamac/mcp/dynamac-status-mcp/run.sh").path
    }

    var body: some View {
        SettingsGroup(title: "LIVE agent status") {
            Text("Agents that connect can report what they are working on, so LIVE task labels show in the notch. Nothing is sent off your Mac.")
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                SettingsActionButton(title: buttonTitle) { Task { await install() } }
                    .disabled(working)
                SettingsActionButton(title: "Copy setup path", isProminent: false) { copyPath() }
            }
            if let message {
                SettingsFootnote(message)
            } else if configured == true {
                SettingsFootnote("Approvals survive reinstalls. Agents only need a restart after first setup or Repair.")
            }
            if let status {
                ForEach(AgentTool.allCases) { tool in
                    Divider()
                    row(for: tool, connected: status.isConfigured(tool))
                }
            }
        }
        .task { await probe() }
    }

    private var buttonTitle: String {
        working ? "Setting up…" : (configured == true ? "Repair LIVE Status" : "Enable LIVE Agent Status")
    }

    @ViewBuilder private func row(for tool: AgentTool, connected: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: tool.symbolName)
                .foregroundStyle(tool == .codex && style != .liquidLight ? DynamacPalette.cobaltInkOnDark : AgentsBauhausStyle.brandColor(for: tool))
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(tool.rawValue).font(.system(size: 13, weight: .medium))
                Text(connected ? "LIVE MCP connected" : "Not connected")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if connected {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.green).accessibilityHidden(true)
            } else {
                SettingsActionButton(title: "Connect", isProminent: false) { Task { await install() } }
                    .disabled(working)
                SettingsActionButton(title: copiedTool == tool ? "Copied" : "Copy prompt", isProminent: false) {
                    AgentLIVEConnect.copyPastePrompt(for: tool)
                    copiedTool = tool
                    message = "Prompt copied. Paste it into \(tool.rawValue) to connect."
                }
            }
        }
        .accessibilityElement(children: connected ? .combine : .contain)
    }

    private func probe() async {
        configured = await DynamacAgentMCPSetup.isConfigured()
        status = await AgentLIVEConnect.refreshStatus()
    }

    private func install() async {
        working = true
        let result = await DynamacAgentMCPSetup.install()
        message = result.message
        working = false
        await probe()
    }

    private func copyPath() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(setupPath, forType: .string)
        message = "Setup path copied. If one-click setup fails, paste it as an MCP command."
    }
}
