import XCTest
@testable import DynamacKit

final class LyricsTimelineTests: XCTestCase {
    func testFractionPrecisionAndRepeatedTimestamps() {
        let lines = LyricsTimeline.parse("[00:01.5][01:02.125]Repeat\n[00:02.05]Next")
        XCTAssertEqual(lines.map(\.time), [1.5, 2.05, 62.125])
        XCTAssertEqual(lines.map(\.text), ["Repeat", "Next", "Repeat"])
    }
    func testBeforeFirstLineAndInstrumentalGapStayEmpty() {
        let lines = LyricsTimeline.parse("[00:05]First\n[00:10]\n[00:20]Second")
        XCTAssertEqual(LyricsTimeline.line(at: 0, in: lines), "")
        XCTAssertEqual(LyricsTimeline.line(at: 5, in: lines), "First")
        XCTAssertEqual(LyricsTimeline.line(at: 15, in: lines), "")
        XCTAssertEqual(LyricsTimeline.line(at: 20, in: lines), "Second")
        XCTAssertEqual(LyricsTimeline.line(at: .nan, in: lines), "")
    }
    func testOffsetAndMalformedTimestamp() {
        let lines = LyricsTimeline.parse("[offset:500]\n[00:03]Hello\n[00:99]Invalid")
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(lines.first?.time, 2.5)
    }
}
