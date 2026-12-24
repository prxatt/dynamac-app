//
//  HelloScriptShape.swift
//  Dynamac — a single-stroke cursive "hello", drawn in a 100 x 40 design grid.
//

import SwiftUI

struct HelloScriptShape: Shape {
    private static let grid = CGSize(width: 100, height: 40)

    func path(in rect: CGRect) -> Path {
        var path = Path()

        // h
        path.move(to: CGPoint(x: 6, y: 6))
        path.addCurve(to: CGPoint(x: 4, y: 34), control1: CGPoint(x: 6, y: 14), control2: CGPoint(x: 5, y: 26))
        path.addCurve(to: CGPoint(x: 17, y: 17), control1: CGPoint(x: 6, y: 24), control2: CGPoint(x: 12, y: 16))
        path.addCurve(to: CGPoint(x: 18, y: 34), control1: CGPoint(x: 22, y: 18), control2: CGPoint(x: 19, y: 28))
        path.addCurve(to: CGPoint(x: 27, y: 28), control1: CGPoint(x: 20, y: 31), control2: CGPoint(x: 24, y: 28))

        // e
        path.addCurve(to: CGPoint(x: 36, y: 20), control1: CGPoint(x: 33, y: 28), control2: CGPoint(x: 38, y: 24))
        path.addCurve(to: CGPoint(x: 28, y: 27), control1: CGPoint(x: 34, y: 16), control2: CGPoint(x: 28, y: 20))
        path.addCurve(to: CGPoint(x: 40, y: 30), control1: CGPoint(x: 28, y: 33), control2: CGPoint(x: 34, y: 35))

        // l
        path.addCurve(to: CGPoint(x: 48, y: 6), control1: CGPoint(x: 43, y: 24), control2: CGPoint(x: 49, y: 8))
        path.addCurve(to: CGPoint(x: 46, y: 30), control1: CGPoint(x: 46, y: 5), control2: CGPoint(x: 44, y: 18))
        path.addCurve(to: CGPoint(x: 54, y: 27), control1: CGPoint(x: 47, y: 34), control2: CGPoint(x: 52, y: 30))

        // l
        path.addCurve(to: CGPoint(x: 59, y: 6), control1: CGPoint(x: 57, y: 22), control2: CGPoint(x: 60, y: 8))
        path.addCurve(to: CGPoint(x: 57, y: 30), control1: CGPoint(x: 57, y: 5), control2: CGPoint(x: 55, y: 18))
        path.addCurve(to: CGPoint(x: 65, y: 27), control1: CGPoint(x: 58, y: 34), control2: CGPoint(x: 63, y: 30))

        // o with a trailing flourish
        path.addCurve(to: CGPoint(x: 74, y: 26), control1: CGPoint(x: 68, y: 22), control2: CGPoint(x: 74, y: 20))
        path.addCurve(to: CGPoint(x: 66, y: 27), control1: CGPoint(x: 74, y: 32), control2: CGPoint(x: 66, y: 34))
        path.addCurve(to: CGPoint(x: 82, y: 27), control1: CGPoint(x: 66, y: 21), control2: CGPoint(x: 74, y: 21))
        path.addCurve(to: CGPoint(x: 92, y: 25), control1: CGPoint(x: 85, y: 29), control2: CGPoint(x: 88, y: 28))

        // Fit the design grid into the rect, preserving aspect ratio.
        let scale = min(rect.width / Self.grid.width, rect.height / Self.grid.height)
        let offsetX = rect.minX + (rect.width - Self.grid.width * scale) / 2
        let offsetY = rect.minY + (rect.height - Self.grid.height * scale) / 2
        return path.applying(
            CGAffineTransform(scaleX: scale, y: scale).concatenating(CGAffineTransform(translationX: offsetX, y: offsetY))
        )
    }
}
