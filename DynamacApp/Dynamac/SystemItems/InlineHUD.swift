import Defaults
import SwiftUI

/// Closed-notch HUD: icon and title left of the notch, bar and percentage right of it.
struct InlineHUD: View {
    @EnvironmentObject var vm: DynamacViewModel
    @Binding var type: SneakContentType
    @Binding var value: CGFloat
    @Binding var icon: String
    @Binding var hoverAnimation: Bool
    @Binding var gestureProgress: CGFloat

    @Default(.showClosedNotchHUDPercentage) private var showPercentage

    private static let referenceHeight: CGFloat = 18
    private static let wingWidth: CGFloat = 132

    private var scale: CGFloat {
        min(1.25, max(0.8, vm.effectiveClosedNotchHeight / Self.referenceHeight))
    }

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: HUDPresentation.symbol(for: type, value: value, override: icon))
                    .font(.system(size: 13 * scale, weight: .semibold))
                    .frame(width: 18 * scale)
                    .opacity(HUDPresentation.iconOpacity(override: icon, value: value))
                    .contentTransition(.symbolEffect(.replace))
                Text(HUDPresentation.title(for: type))
                    .font(.system(size: max(10, 11 * scale), weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(.white)
            .padding(.leading, 10)
            .frame(width: Self.wingWidth, alignment: .leading)

            PhysicalNotchPlug(width: vm.closedNotchSize.width, height: vm.effectiveClosedNotchHeight)

            trailing
                .padding(.trailing, 12)
                .frame(width: Self.wingWidth, alignment: .trailing)
        }
        .frame(height: vm.effectiveClosedNotchHeight)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(HUDPresentation.title(for: type))
    }

    @ViewBuilder private var trailing: some View {
        if type == .mic {
            Text(value <= 0 ? "muted" : "unmuted")
                .font(.system(size: max(10, 11 * scale), weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
        } else {
            HStack(spacing: 6) {
                DraggableProgressBar(value: $value, onChange: { new in
                    HUDPresentation.commit(type: type, value: new)
                }, isCompact: true)
                .frame(width: showPercentage ? 52 : 72)
                if showPercentage || (type == .volume && value <= 0) {
                    Text(HUDPresentation.percentText(type: type, value: value))
                        .font(.system(size: max(10, 11 * scale), weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.8))
                        .lineLimit(1)
                }
            }
        }
    }
}
