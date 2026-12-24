import Defaults
import SwiftUI

/// Expanded closed-notch indicator: icon, draggable bar and optional percentage in one row.
struct SystemEventIndicatorModifier: View {
    @Binding var eventType: SneakContentType
    @Binding var value: CGFloat
    @Binding var icon: String
    var sendEventBack: (CGFloat) -> Void

    @Default(.showClosedNotchHUDPercentage) private var showPercentage

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: HUDPresentation.symbol(for: eventType, value: value, override: icon))
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 20)
                .opacity(HUDPresentation.iconOpacity(override: icon, value: value))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(.white)

            if eventType == .mic {
                Text(HUDPresentation.micText(value: value))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer(minLength: 0)
            } else {
                DraggableProgressBar(value: $value, onChange: sendEventBack)
                if showPercentage {
                    Text(HUDPresentation.percentText(type: eventType, value: value))
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 35, alignment: .trailing)
                }
            }
        }
        // Inset past the notch's rounded bottom corners so the icon and bar end are never clipped.
        .padding(.horizontal, 20)
        .padding(.top, 2)
        .frame(minWidth: 240, maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(HUDPresentation.title(for: eventType))
    }
}
