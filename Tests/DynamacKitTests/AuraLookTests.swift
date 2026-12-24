import AppKit
import XCTest
@testable import DynamacKit

final class AuraLookTests: XCTestCase {
    private let warm: [NSColor] = [
        NSColor(srgbRed: 0.45, green: 0.12, blue: 0.35, alpha: 1), NSColor(srgbRed: 0.78, green: 0.30, blue: 0.62, alpha: 1),
        NSColor(srgbRed: 0.95, green: 0.55, blue: 0.45, alpha: 1), NSColor(srgbRed: 0.93, green: 0.62, blue: 0.92, alpha: 1),
        NSColor(srgbRed: 0.98, green: 0.85, blue: 0.95, alpha: 1),
    ]
    private let gray: [NSColor] = (1...5).map { NSColor(white: CGFloat($0) * 0.18, alpha: 1) }

    func testSameSongAlwaysGetsTheSameLook() {
        XCTAssertEqual(AuraLook.make(palette: warm, seed: "Song\u{1F}Artist", duration: 200),
                       AuraLook.make(palette: warm, seed: "Song\u{1F}Artist", duration: 200))
    }

    func testDifferentSongsSpreadAcrossStylesAndSettings() {
        let looks = (0..<80).map { AuraLook.make(palette: warm, seed: "Track \($0)", duration: 200) }
        XCTAssertEqual(Set(looks.map(\.style)).count, 5, "all five styles appear")
        XCTAssertGreaterThan(Set(looks.map { Int($0.angle * 10) }).count, 20, "directions vary continuously")
    }

    func testStopsAreFiveAndWidenTheLightnessRange() {
        let look = AuraLook.make(palette: warm, seed: "x", duration: 200)
        XCTAssertEqual(look.stops.count, 5)
        XCTAssertLessThan(look.stops[0].l, 0.4)
        XCTAssertGreaterThan(look.stops[4].l, 0.7)
        XCTAssertTrue(zip(look.stops, look.stops.dropFirst()).allSatisfy { $0.l <= $1.l + 0.001 }, "dark to light")
    }

    func testGrayCoverStaysGray() {
        for seed in ["a", "b", "c", "d"] {
            let look = AuraLook.make(palette: gray, seed: seed, duration: 200)
            XCTAssertTrue(look.stops.allSatisfy { $0.chroma < 0.02 }, "no color is invented for a gray cover")
        }
    }

    func testNearlyOneHueGetsNeighbouringHues() {
        let reds = (1...5).map { NSColor(srgbRed: 0.35 + 0.12 * CGFloat($0), green: 0.05, blue: 0.08, alpha: 1) }
        let look = AuraLook.make(palette: reds, seed: "reds", duration: 200)
        let hues = look.stops.filter { $0.chroma > 0.05 }.map(\.hue)
        XCTAssertGreaterThan((hues.max() ?? 0) - (hues.min() ?? 0), 0.25, "the gradient has somewhere to travel")
    }
}
