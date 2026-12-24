//
//  CustomSlider.swift
//  Dynamac — thin capsule slider used for playback position and volume.
//

import SwiftUI

struct CustomSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var color: Color
    var trackBackground: Color
    @Binding var dragging: Bool
    @Binding var lastDragged: Date
    /// Called once on release with the final value.
    var onValueChange: ((Double) -> Void)?
    /// Called continuously while dragging.
    var onDragChange: ((Double) -> Void)?

    private let restingHeight: CGFloat = 4.5
    private let draggingHeight: CGFloat = 7.5
    private let hitHeight: CGFloat = 12

    private var span: Double { max(range.upperBound - range.lowerBound, .leastNonzeroMagnitude) }

    private var fraction: CGFloat {
        CGFloat(min(max((value - range.lowerBound) / span, 0), 1))
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let trackHeight = dragging ? draggingHeight : restingHeight

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(trackBackground)
                    .frame(height: trackHeight)
                Capsule()
                    .fill(color)
                    .frame(width: max(0, width * fraction), height: trackHeight)
            }
            .frame(maxHeight: .infinity, alignment: .center)
            .contentShape(Rectangle())
            .gesture(
                // Zero minimum distance: the whole strip responds from the first touch.
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        dragging = true
                        value = value(atX: drag.location.x, width: width)
                        onDragChange?(value)
                    }
                    .onEnded { drag in
                        value = value(atX: drag.location.x, width: width)
                        dragging = false
                        lastDragged = Date()
                        onValueChange?(value)
                    }
            )
            .animation(.easeOut(duration: 0.12), value: dragging)
        }
        .frame(height: hitHeight)
    }

    private func value(atX x: CGFloat, width: CGFloat) -> Double {
        guard width > 0 else { return range.lowerBound }
        let clamped = min(max(x / width, 0), 1)
        return range.lowerBound + Double(clamped) * span
    }
}
