import Defaults
import SwiftUI

struct ShelfSettings: View {
    @ObservedObject private var quickShare = QuickShareService.shared
    @Default(.dynamacShelf) private var shelfEnabled
    @Default(.openShelfByDefault) private var openByDefault
    @Default(.expandedDragDetection) private var dragDetection
    @Default(.copyOnDrag) private var copyOnDrag
    @Default(.autoRemoveShelfItems) private var autoRemove
    @Default(.quickShareProvider) private var providerID

    private var selectedProvider: QuickShareProvider? {
        quickShare.availableProviders.first { $0.id == providerID }
    }

    var body: some View {
        SettingsPage {
            SettingsGroup(title: "Shelf") {
                SettingsToggleRow("Enable shelf", isOn: $shelfEnabled)
                Divider()
                SettingsToggleRow("Open shelf by default", isOn: $openByDefault)
                Divider()
                SettingsToggleRow("Open shelf when dragging files over the notch", isOn: $dragDetection)
                Divider()
                SettingsToggleRow("Copy files when dragging out", detail: "Off moves the file instead.", isOn: $copyOnDrag)
                Divider()
                SettingsToggleRow("Remove from shelf after dragging", isOn: $autoRemove)
            }
            SettingsGroup(title: "Quick Share") {
                HStack(spacing: 12) {
                    providerIcon
                    VStack(alignment: .leading, spacing: 3) {
                        Text(providerID).font(.system(size: 13, weight: .medium))
                        Text("Files dropped on Quick Share are sent with \(providerID).")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 16)
                    Picker("Quick Share service", selection: $providerID) {
                        ForEach(quickShare.availableProviders) { Text($0.id).tag($0.id) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            }
        }
        .task { await QuickShareService.shared.ensureDiscovered() }
    }

    @ViewBuilder private var providerIcon: some View {
        if let data = selectedProvider?.imageData, let image = NSImage(data: data) {
            Image(nsImage: image).resizable().scaledToFit().frame(width: 32, height: 32).accessibilityHidden(true)
        } else {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 18, weight: .medium))
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
        }
    }
}
