import Defaults
import SwiftUI

/// Capsule track with a fill that follows taps and drags.
struct DraggableProgressBar: View {
    @Binding var value: CGFloat
    var onChange: ((CGFloat) -> Void)? = nil
    var isCompact = false

    @Default(.enableGradient) private var useGradient
    @Default(.systemEventIndicatorUseAccent) private var useAccent
    @Default(.systemEventIndicatorShadow) private var useGlow
    @GestureState private var dragging = false
    @State private var lastSent: CGFloat = -1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var thickness: CGFloat {
        let base: CGFloat = isCompact ? 5 : 6
        return dragging ? base + 3 : base
    }

    private var tint: Color { useAccent ? Color.effectiveAccent : .white }

    private var fill: AnyShapeStyle {
        useGradient
            ? AnyShapeStyle(LinearGradient(colors: [tint, tint.opacity(0.45)], startPoint: .trailing, endPoint: .leading))
            : AnyShapeStyle(tint)
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(.tertiary)
                if value > 0 {
                    Capsule()
                        .fill(fill)
                        .frame(width: max(thickness, width * min(value, 1)))
                        .shadow(color: useGlow ? tint.opacity(0.6) : .clear, radius: useGlow ? 4 : 0)
                }
            }
            .frame(height: thickness)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($dragging) { _, state, _ in state = true }
                    .onChanged { drag in
                        guard width > 0 else { return }
                        let next = min(max(drag.location.x / width, 0), 1)
                        value = next
                        // Skip sub-percent changes so slow helpers are not flooded.
                        if abs(next - lastSent) >= 0.01 || next == 0 || next == 1 {
                            lastSent = next
                            onChange?(next)
                        }
                    }
                    .onEnded { _ in lastSent = -1 }
            )
        }
        .frame(height: 14)
        .animation(reduceMotion ? nil : .smooth(duration: 0.18), value: dragging)
        .accessibilityElement()
        .accessibilityLabel("Level")
        .accessibilityValue("\(Int((value * 100).rounded())) percent")
        .accessibilityAdjustableAction { direction in
            let step: CGFloat = 0.0625
            let next = min(max(value + (direction == .increment ? step : -step), 0), 1)
            value = next
            onChange?(next)
        }
    }
}
