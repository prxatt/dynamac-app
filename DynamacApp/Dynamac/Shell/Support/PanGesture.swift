//
//  PanGesture.swift
//  Dynamac — `View.panGesture`, a drag and scroll-wheel hybrid.
//

import AppKit
import SwiftUI

extension View {
    /// Reports an accumulated pan along `direction`, from either a mouse drag or a
    /// scroll gesture. The drag is simultaneous and has a 28 pt floor so it never
    /// steals plain button clicks.
    func panGesture(
        direction: PanDirection,
        threshold: CGFloat = 4,
        action: @escaping (CGFloat, NSEvent.Phase) -> Void
    ) -> some View {
        modifier(PanGestureModifier(direction: direction, threshold: threshold, action: action))
    }
}

private struct PanGestureModifier: ViewModifier {
    let direction: PanDirection
    let threshold: CGFloat
    let action: (CGFloat, NSEvent.Phase) -> Void

    @State private var dragHasBegun = false

    func body(content: Content) -> some View {
        content
            .simultaneousGesture(
                DragGesture(minimumDistance: 28)
                    .onChanged { value in
                        let travelled = max(0, direction.signed(from: value.translation))
                        if !dragHasBegun {
                            dragHasBegun = true
                            action(travelled, .began)
                        } else {
                            action(travelled, .changed)
                        }
                    }
                    .onEnded { value in
                        let travelled = max(0, direction.signed(from: value.translation))
                        dragHasBegun = false
                        action(travelled, .ended)
                    }
            )
            .background {
                PanScrollMonitorView(direction: direction, threshold: threshold, action: action)
                    .accessibilityHidden(true)
            }
    }
}
