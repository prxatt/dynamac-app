import XCTest
@testable import DynamacKit

final class ClaudeAccountUsageTests: XCTestCase {
    private func payload(_ usage: String) -> AgentStatusPayload? {
        AgentStatusPayload.decode(#"{"agents":{},"accountUsage":{"claude":\#(usage)}}"#)
    }

    func testDecodesBothWindowsAndComputesRemaining() throws {
        let now = ISO8601DateFormatter().string(from: Date())
        let usage = try XCTUnwrap(payload(#"{"fiveHour":{"usedPercent":37.5,"resetsAt":1900000000},"sevenDay":{"usedPercent":80},"observedAt":"\#(now)"}"#)?.claudeAccountUsage)
        XCTAssertEqual(usage.fiveHour?.remainingPercent ?? 0, 62.5, accuracy: 0.01)
        XCTAssertEqual(usage.sevenDay?.remainingPercent ?? 0, 20, accuracy: 0.01)
        XCTAssertNotNil(usage.fiveHour?.resetsAt)
        XCTAssertNil(usage.sevenDay?.resetsAt)
        XCTAssertTrue(usage.isFresh())
    }

    func testImpossibleOrMissingNumbersAreNotShown() {
        let now = ISO8601DateFormatter().string(from: Date())
        XCTAssertNil(payload(#"{"fiveHour":{"usedPercent":140},"observedAt":"\#(now)"}"#)?.claudeAccountUsage?.fiveHour)
        XCTAssertNil(AgentStatusPayload.decode(#"{"agents":{}}"#)?.claudeAccountUsage)
        XCTAssertNil(payload(#"{"observedAt":"not a date"}"#)?.claudeAccountUsage)
    }

    func testWindowsStayUntilTheirOwnResetAndAreMarkedAged() throws {
        let hourAgo = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-3600))
        let future = Date().addingTimeInterval(7200).timeIntervalSince1970
        let usage = try XCTUnwrap(payload(#"{"fiveHour":{"usedPercent":10,"resetsAt":\#(future)},"sevenDay":{"usedPercent":50},"observedAt":"\#(hourAgo)"}"#)?.claudeAccountUsage)
        XCTAssertNotNil(usage.usable(usage.fiveHour), "still before its reset")
        XCTAssertNotNil(usage.usable(usage.sevenDay), "no reset time but under six hours old")
        XCTAssertTrue(usage.isAged())
        XCTAssertNil(usage.usable(usage.fiveHour, now: Date().addingTimeInterval(3 * 3600)), "past its reset")
        XCTAssertNil(usage.usable(usage.sevenDay, now: Date().addingTimeInterval(7 * 3600)), "six hours without a reset time")
        XCTAssertFalse(ClaudeAccountUsage(fiveHour: nil, sevenDay: nil, observedAt: Date()).isFresh())
    }
}
