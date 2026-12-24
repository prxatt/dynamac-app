//
//  PanDirection.swift
//  Dynamac — direction helper for the notch pan gesture.
//

import CoreGraphics

/// Axis-aligned direction in screen space (y grows downward, as in SwiftUI).
enum PanDirection {
    case left, right, up, down

    var isHorizontal: Bool {
        self == .left || self == .right
    }

    /// +1 when travelling toward positive x/y, -1 otherwise.
    var sign: CGFloat {
        switch self {
        case .right, .down: 1
        case .left, .up: -1
        }
    }

    /// Distance travelled in this direction for a translation (positive = along).
    func signed(from translation: CGSize) -> CGFloat {
        signed(deltaX: translation.width, deltaY: translation.height)
    }

    func signed(deltaX: CGFloat, deltaY: CGFloat) -> CGFloat {
        (isHorizontal ? deltaX : deltaY) * sign
    }
}
