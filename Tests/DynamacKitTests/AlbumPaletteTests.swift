import AppKit
import XCTest
@testable import DynamacKit

final class AlbumPaletteTests: XCTestCase {
    private func image(_ draw: (CGContext, Int) -> Void) -> CGImage {
        let side = 64
        let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        draw(context, side)
        return context.makeImage()!
    }

    func testSolidRedCoverGivesRedTones() {
        let cover = image { context, side in
            context.setFillColor(CGColor(red: 0.9, green: 0.1, blue: 0.1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        }
        let colors = AlbumPalette.extract(from: cover)
        XCTAssertEqual(colors.count, 5)
        for color in colors {
            var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
            color.usingColorSpace(.deviceRGB)!.getHue(&h, saturation: &s, brightness: &v, alpha: &a)
            XCTAssertTrue(h < 0.04 || h > 0.96, "every shade stays red, got hue \(h)")
        }
    }

    func testTwoColorCoverKeepsBothHues() {
        let cover = image { context, side in
            context.setFillColor(CGColor(red: 0.1, green: 0.3, blue: 0.9, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: side / 2, height: side))
            context.setFillColor(CGColor(red: 0.95, green: 0.7, blue: 0.1, alpha: 1)); context.fill(CGRect(x: side / 2, y: 0, width: side / 2, height: side))
        }
        let hues = AlbumPalette.extract(from: cover).map { color -> CGFloat in
            var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
            color.usingColorSpace(.deviceRGB)!.getHue(&h, saturation: &s, brightness: &v, alpha: &a); return h
        }
        XCTAssertTrue(hues.contains { abs($0 - 0.62) < 0.06 }, "blue present")
        XCTAssertTrue(hues.contains { abs($0 - 0.12) < 0.06 }, "yellow present")
    }

    func testGrayCoverStaysGray() {
        let cover = image { context, side in
            context.setFillColor(CGColor(gray: 0.1, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: side, height: side / 2))
            context.setFillColor(CGColor(gray: 0.8, alpha: 1)); context.fill(CGRect(x: 0, y: side / 2, width: side, height: side / 2))
        }
        let colors = AlbumPalette.extract(from: cover)
        XCTAssertEqual(colors.count, 5)
        for color in colors {
            let c = color.usingColorSpace(.deviceRGB)!
            XCTAssertLessThan(abs(c.redComponent - c.blueComponent), 0.05, "no invented color")
        }
    }
}
