import Defaults
import SwiftUI

/// Horizontally scrolling row of pills for choosing one of the Advanced sections.
struct SettingsChipBar: View {
    @Binding var selection: AdvancedSection
    @Default(.dynamacGlassStyle) private var style

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(AdvancedSection.allCases) { section in
                    let isSelected = selection == section
                    Button { selection = section } label: {
                        Text(section.rawValue)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(isSelected ? Color.white : DynamacChrome.secondaryLabel(for: style))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(isSelected ? DynamacPalette.cobalt : DynamacChrome.tabBarTrack(for: style), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 24)
        }
        .accessibilityLabel("Advanced sections")
    }
}
