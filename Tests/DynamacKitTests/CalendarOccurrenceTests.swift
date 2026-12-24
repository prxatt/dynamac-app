import XCTest
@testable import DynamacKit

final class CalendarOccurrenceTests: XCTestCase {
    func testOccurrenceIDRoundTrips() {
        let date = Date(timeIntervalSince1970: 1_793_000_000)
        let id = CalendarOccurrence.id(item: "ABC:123", occurrence: date)
        let parts = CalendarOccurrence.split(id)
        XCTAssertEqual(parts.item, "ABC:123")
        XCTAssertEqual(parts.occurrence, date)
    }

    func testPlainIDStaysPlain() {
        XCTAssertEqual(CalendarOccurrence.split("ABC").item, "ABC")
        XCTAssertNil(CalendarOccurrence.split("ABC").occurrence)
        XCTAssertEqual(CalendarOccurrence.id(item: "ABC", occurrence: nil), "ABC")
    }

    func testRepeatingOccurrencesGetDistinctIDs() {
        let a = CalendarOccurrence.id(item: "S", occurrence: Date(timeIntervalSince1970: 0))
        let b = CalendarOccurrence.id(item: "S", occurrence: Date(timeIntervalSince1970: 604_800))
        XCTAssertNotEqual(a, b)
    }

    private func time(_ hour: Int, _ minute: Int) -> Date {
        var parts = DateComponents(year: 2026, month: 10, day: 27, hour: hour, minute: minute)
        parts.timeZone = .current
        return Calendar.current.date(from: parts)!
    }

    func testMeetingFocusUsesWholeMeetingBeforeItStarts() {
        XCTAssertEqual(MeetingFocus.seconds(startMinutes: 11 * 60 + 30, endMinutes: 12 * 60, allDay: false, now: time(10, 0)), 30 * 60)
    }

    func testMeetingFocusUsesWhatIsLeftDuringIt() {
        XCTAssertEqual(MeetingFocus.seconds(startMinutes: 11 * 60 + 30, endMinutes: 12 * 60, allDay: false, now: time(11, 45)), 15 * 60)
    }

    func testMeetingFocusRefusesAllDayAndFinished() {
        XCTAssertNil(MeetingFocus.seconds(startMinutes: 0, endMinutes: 1440, allDay: true, now: time(9, 0)))
        XCTAssertNil(MeetingFocus.seconds(startMinutes: 9 * 60, endMinutes: 10 * 60, allDay: false, now: time(11, 0)))
    }
}
