import Defaults
import SwiftUI

/// Header HUD shown while the notch is open: a dark capsule with icon, bar and percentage.
struct OpenNotchHUD: View {
    @Binding var type: SneakContentType
    @Binding var value: CGFloat
    @Binding var icon: String

    @Default(.showOpenNotchHUDPercentage) private var showPercentage

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: HUDPresentation.symbol(for: type, value: value, override: icon, tiers: .thirds))
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 18)
                .opacity(HUDPresentation.iconOpacity(override: icon, value: value))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(.white)

            if type == .mic {
                Text(HUDPresentation.micText(value: value, short: true))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
            } else {
                DraggableProgressBar(value: $value, onChange: { new in
                    HUDPresentation.commit(type: type, value: new)
                })
                .frame(width: showPercentage ? 64 : 90)
                if showPercentage {
                    Text(HUDPresentation.percentText(type: type, value: value))
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(minWidth: 34, alignment: .trailing)
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 28)
        .background(Capsule().fill(Color.black))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.2), lineWidth: 0.5))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(HUDPresentation.title(for: type))
    }
}
