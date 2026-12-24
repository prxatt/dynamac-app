import Defaults
import SwiftUI

/// Title with an optional detail line and badge, used as the label of toggles, pickers and sliders.
struct SettingsRowLabel: View {
    let title: String
    var detail: String?
    var badge: String?
    var icon: String?
    var tint: Color = DynamacPalette.cobalt
    @Default(.dynamacGlassStyle) private var style

    var body: some View {
        HStack(spacing: 12) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(SettingsInk.symbol(tint, for: style))
                    .frame(width: 32, height: 36)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(title).font(.system(size: 13, weight: .medium))
                    if let badge { SettingsBadge(badge) }
                }
                if let detail {
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
