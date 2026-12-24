import XCTest
@testable import DynamacKit

final class FocusDurationControlTests: XCTestCase {
    func testScrubbingIsRelativeAndReversible() {
        XCTAssertEqual(FocusDurationControl.scrubbed(from: 25, translation: 24), 35)
        XCTAssertEqual(FocusDurationControl.scrubbed(from: 25, translation: -24), 15)
        XCTAssertEqual(FocusDurationControl.scrubbed(from: 25, translation: 0), 25)
    }
    func testHourBoundaryDoesNotChangeTheStep() {
        XCTAssertEqual(FocusDurationControl.clamped(55 + FocusDurationControl.step), 60)
        XCTAssertEqual(FocusDurationControl.clamped(60 - FocusDurationControl.step), 55)
        XCTAssertEqual(FocusDurationControl.clamped(60 + FocusDurationControl.step), 65)
    }
    func testBoundsAndInvalidInputRemainSafe() {
        XCTAssertEqual(FocusDurationControl.scrubbed(from: 25, translation: -.infinity), 25)
        XCTAssertEqual(FocusDurationControl.scrubbed(from: 25, translation: .nan), 25)
        XCTAssertEqual(FocusDurationControl.scrubbed(from: 25, translation: -10_000), 5)
        XCTAssertEqual(FocusDurationControl.scrubbed(from: 25, translation: 10_000), 240)
        XCTAssertEqual(FocusDurationControl.clamped(Int.min), 5)
        XCTAssertEqual(FocusDurationControl.clamped(Int.max), 240)
    }
}
