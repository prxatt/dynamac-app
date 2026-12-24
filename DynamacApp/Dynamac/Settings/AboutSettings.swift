import AppKit
import Defaults
import SwiftUI

struct AboutSettings: View {
    @Default(.dynamacGlassStyle) private var style
    @State private var showBuild = false
    @State private var copiedDiagnostics = false

    private var version: String {
        let release = Bundle.main.releaseVersionNumber ?? DynamacBrand.marketingVersion
        let build = Bundle.main.buildVersionNumber ?? DynamacBrand.buildNumber
        return showBuild ? "\(release) (\(build))" : release
    }

    private var legalURL: URL? { Bundle.main.url(forResource: "Legal", withExtension: nil) }

    var body: some View {
        SettingsPage {
            header
            SettingsCard {
                row("App", DynamacBrand.name)
                Divider()
                row("Release", DynamacBrand.releaseName)
                Divider()
                HStack {
                    Text("Version").font(.system(size: 13, weight: .medium))
                    Spacer()
                    Button { showBuild.toggle() } label: {
                        Text(version).font(.system(size: 13)).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Version \(version)")
                    .accessibilityHint("Shows or hides the build number")
                }
                Divider()
                row("Made by", DynamacBrand.company)
            }
            SettingsGroup(title: "Price and licence") {
                Text("Free. No account.").font(.system(size: 13, weight: .medium))
                Text(DynamacLicense.summary).font(.system(size: 11)).foregroundStyle(.secondary)
                if let tip = DynamacBrand.tipURL {
                    Divider()
                    HStack {
                        SettingsFootnote(DynamacBrand.tipLine)
                        SettingsActionButton(title: "Leave a tip", systemImage: "heart.fill") { NSWorkspace.shared.open(tip) }
                    }
                }
            }
            SettingsGroup(title: "Links") {
                HStack(spacing: 8) {
                    if let site = DynamacBrand.websiteURL {
                        SettingsActionButton(title: "Website", systemImage: "globe", isProminent: false) { NSWorkspace.shared.open(site) }
                    }
                    if let source = DynamacLicense.sourceURL {
                        SettingsActionButton(title: "Source", systemImage: "chevron.left.forwardslash.chevron.right", isProminent: false) { NSWorkspace.shared.open(source) }
                    }
                    if let legalURL {
                        SettingsActionButton(title: "Licence notices", systemImage: "doc.text", isProminent: false) { NSWorkspace.shared.open(legalURL) }
                    }
                    if let support = DynamacBrand.supportURL {
                        SettingsActionButton(title: "Report an issue", systemImage: "exclamationmark.bubble", isProminent: false) {
                            NSWorkspace.shared.open(support)
                        }
                    }
                }
                Divider()
                HStack(spacing: 10) {
                    SettingsActionButton(title: copiedDiagnostics ? "Copied" : "Copy diagnostics", systemImage: copiedDiagnostics ? "checkmark" : "doc.on.clipboard", isProminent: false) {
                        DiagnosticsReport.copy()
                        copiedDiagnostics = true
                        Task { try? await Task.sleep(for: .seconds(2)); copiedDiagnostics = false }
                    }
                    SettingsFootnote("Version, macOS, permissions and settings only. Nothing is sent; paste it into a support email.")
                }
                Divider()
                SurfaceTensionCredit()
            }
            VStack(alignment: .leading, spacing: 2) {
                SettingsFootnote(DynamacBrand.credits)
                SettingsFootnote(DynamacBrand.copyright)
            }
            .padding(.horizontal, 4)
        }
    }

    private var header: some View {
        HStack(spacing: 16) {
            Image(nsImage: DynamacBrand.icon)
                .resizable().frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(DynamacBrand.name).font(.system(size: 20, weight: .semibold))
                Text(DynamacBrand.tagline).font(.system(size: 12)).foregroundStyle(.secondary)
                Text(DynamacBrand.shortDescription)
                    .font(.system(size: 12))
                    .foregroundStyle(DynamacChrome.secondaryLabel(for: style))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.system(size: 13, weight: .medium))
            Spacer()
            Text(value).font(.system(size: 13)).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
