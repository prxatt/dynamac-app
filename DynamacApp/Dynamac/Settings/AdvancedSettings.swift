import SwiftUI

struct AdvancedSettings: View {
    @State private var section: AdvancedSection = .notch

    var body: some View {
        VStack(spacing: 14) {
            SettingsChipBar(selection: $section)
            // Only the selected page exists, so nothing else is built or observed.
            Group {
                switch section {
                case .notch: NotchGesturesSettings()
                case .appearance: AppearanceDetailsSettings()
                case .media: MediaSettings()
                case .planning: CalendarSettings()
                case .huds: HUDSettings()
                case .sharing: ShelfSettings()
                case .shortcuts: ShortcutsSettings()
                case .troubleshooting: TroubleshootingSettings()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
