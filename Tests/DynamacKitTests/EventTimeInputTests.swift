import XCTest
@testable import DynamacKit

final class EventTimeInputTests: XCTestCase {
    func testNoonMidnightAndExactMinute() {
        XCTAssertEqual(EventTimeInput.minutes(hour: "12", minute: "00", afternoon: false), 0)
        XCTAssertEqual(EventTimeInput.minutes(hour: "12", minute: "00", afternoon: true), 720)
        XCTAssertEqual(EventTimeInput.minutes(hour: "9", minute: "37", afternoon: true), 1297)
        XCTAssertEqual(EventTimeInput.minutes(hour: "11", minute: "59", afternoon: true), 1439)
    }
    func testInvalidDraftDoesNotProduceASavableTime() {
        for (hour, minute) in [("", "00"), ("0", "00"), ("13", "00"), ("9", "60"), ("9", "-1"), ("x", "30")] {
            XCTAssertNil(EventTimeInput.minutes(hour: hour, minute: minute, afternoon: false))
        }
    }
}
