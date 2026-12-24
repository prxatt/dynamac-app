import XCTest
@testable import DynamacKit

final class ClaudeLocalUsageTests: XCTestCase {
    private func decode(_ local: String) -> ClaudeLocalUsage? {
        AgentStatusPayload.decode(#"{"agents":{},"accountUsage":{"claudeLocal":\#(local)}}"#)?.claudeLocalUsage
    }

    func testCurrentBlockSharesAndCountsDown() throws {
        // A whole-second clock keeps the minute rounding deterministic.
        let now = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
        let iso = ISO8601DateFormatter().string(from: now)
        let end = now.addingTimeInterval(3 * 3600 + 12 * 60).timeIntervalSince1970
        let usage = try XCTUnwrap(decode(#"{"blockEnd":\#(end),"blockTokens":300,"peakBlockTokens":1200,"observedAt":"\#(iso)"}"#))
        XCTAssertTrue(usage.isCurrent(now: now))
        XCTAssertEqual(usage.shareOfPeak, 0.25, accuracy: 0.001)
        XCTAssertEqual(usage.timeLeftText(now: now), "3h 12m left")
        XCTAssertEqual(usage.timeLeftText(now: now.addingTimeInterval(3 * 3600 + 10 * 60 + 30)), "2m left")
    }

    func testWeeklyShareNeedsACompleteHistory() throws {
        let iso = ISO8601DateFormatter().string(from: Date())
        let done = try XCTUnwrap(decode(#"{"blockTokens":0,"weekTokens":250,"peakWeekTokens":1000,"complete":true,"observedAt":"\#(iso)"}"#))
        XCTAssertTrue(done.hasWeek())
        XCTAssertEqual(done.weekShareOfPeak, 0.25, accuracy: 0.001)
        let counting = try XCTUnwrap(decode(#"{"blockTokens":0,"weekTokens":250,"peakWeekTokens":1000,"complete":false,"observedAt":"\#(iso)"}"#))
        XCTAssertFalse(counting.hasWeek(), "peaks are not trusted until the whole history is counted")
        let legacy = try XCTUnwrap(decode(#"{"blockTokens":5,"observedAt":"\#(iso)"}"#))
        XCTAssertFalse(legacy.hasWeek())
    }

    func testEndedOrIdleBlocksAreNotShownAndBadNumbersAreRejected() throws {
        let iso = ISO8601DateFormatter().string(from: Date())
        let past = Date().addingTimeInterval(-60).timeIntervalSince1970
        XCTAssertFalse(try XCTUnwrap(decode(#"{"blockEnd":\#(past),"blockTokens":10,"peakBlockTokens":10,"observedAt":"\#(iso)"}"#)).isCurrent())
        XCTAssertFalse(try XCTUnwrap(decode(#"{"peakBlockTokens":10,"blockTokens":0,"observedAt":"\#(iso)"}"#)).isCurrent())
        XCTAssertNil(decode(#"{"blockTokens":-5,"observedAt":"\#(iso)"}"#))
        XCTAssertNil(decode(#"{"blockTokens":5,"observedAt":"nope"}"#))
    }
}
