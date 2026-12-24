//
//  NotchShape.swift
//  Dynamac — the silhouette of the notch.
//
//  The top corners flare outward so the shape melts into the menu bar; the
//  bottom corners are plainly rounded. Both radii animate.
//

import SwiftUI

struct NotchShape: Shape {
    var topCornerRadius: CGFloat
    var bottomCornerRadius: CGFloat

    init(topCornerRadius: CGFloat? = nil, bottomCornerRadius: CGFloat? = nil) {
        self.topCornerRadius = topCornerRadius ?? Self.closedTop
        self.bottomCornerRadius = bottomCornerRadius ?? Self.closedBottom
    }

    private static let closedTop: CGFloat = 6
    private static let closedBottom: CGFloat = 14

    /// Both radii travel together as one interpolated pair.
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(topCornerRadius, bottomCornerRadius) }
        set { (topCornerRadius, bottomCornerRadius) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        // Keep the radii sane if the rect is momentarily tiny during an animation.
        let top = max(0, min(topCornerRadius, rect.width / 2, rect.height / 2))
        let bottom = max(0, min(bottomCornerRadius, rect.width / 2 - top, rect.height - top))

        let left = rect.minX
        let right = rect.maxX
        let upper = rect.minY
        let lower = rect.maxY

        var path = Path()
        path.move(to: CGPoint(x: left, y: upper))

        // Left flare: curve down and inward, ending `top` points inside the rect.
        path.addQuadCurve(
            to: CGPoint(x: left + top, y: upper + top),
            control: CGPoint(x: left + top, y: upper)
        )

        // Left edge down to the start of the rounded bottom corner.
        path.addLine(to: CGPoint(x: left + top, y: lower - bottom))

        // Bottom-left corner.
        path.addQuadCurve(
            to: CGPoint(x: left + top + bottom, y: lower),
            control: CGPoint(x: left + top, y: lower)
        )

        // Bottom edge.
        path.addLine(to: CGPoint(x: right - top - bottom, y: lower))

        // Bottom-right corner.
        path.addQuadCurve(
            to: CGPoint(x: right - top, y: lower - bottom),
            control: CGPoint(x: right - top, y: lower)
        )

        // Right edge up to the flare.
        path.addLine(to: CGPoint(x: right - top, y: upper + top))

        // Right flare back out to the top-right corner.
        path.addQuadCurve(
            to: CGPoint(x: right, y: upper),
            control: CGPoint(x: right - top, y: upper)
        )

        path.closeSubpath()
        return path
    }
}
