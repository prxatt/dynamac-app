import XCTest
@testable import DynamacKit

final class AgentCompletionLedgerTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    func testOnlyReportedCompletionCreatesUnreadResult() {
        var ledger = AgentCompletionLedger()
        XCTAssertFalse(ledger.isUnread("Codex::one"))
        ledger.replace(["Codex::one": now], now: now)
        XCTAssertTrue(ledger.isUnread("Codex::one"))
        ledger.view("Codex::one")
        XCTAssertFalse(ledger.isUnread("Codex::one"))
        var relaunched = AgentCompletionLedger(acknowledged: ledger.acknowledged)
        relaunched.replace(["Codex::one": now], now: now)
        XCTAssertFalse(relaunched.isUnread("Codex::one"))
        relaunched.replace(["Codex::one": now.addingTimeInterval(1)], now: now.addingTimeInterval(1))
        XCTAssertTrue(relaunched.isUnread("Codex::one"))
    }

    func testSessionsRemainIndependentAndRemovedEventCannotGlow() {
        var ledger = AgentCompletionLedger()
        ledger.replace(["Codex::one": now, "Codex::two": now], now: now)
        ledger.view("Codex::one")
        XCTAssertTrue(ledger.isUnread("Codex::two"))
        ledger.replace(["Codex::two": now], now: now)
        XCTAssertFalse(ledger.isUnread("Codex::one"))
        XCTAssertEqual(ledger.acknowledged["Codex::one"], now)
        ledger.replace([:], now: now)
        XCTAssertFalse(ledger.isUnread("Codex::two"))
    }

    func testRejectsInvalidAndFutureDatesAndBoundsRetention() {
        var events = Dictionary(uniqueKeysWithValues: (0..<200).map { ("Codex::\($0)", now.addingTimeInterval(Double(-$0))) })
        events["invalid"] = .distantPast
        events["future"] = now.addingTimeInterval(6)
        var ledger = AgentCompletionLedger()
        ledger.replace(events, now: now)
        XCTAssertEqual(ledger.events.count, 128)
        XCTAssertTrue(ledger.isUnread("Codex::0"))
        XCTAssertFalse(ledger.isUnread("Codex::128"))
        XCTAssertFalse(ledger.isUnread("invalid"))
        XCTAssertFalse(ledger.isUnread("future"))
    }

    func testLegacyReportSupersedesOldResultWithoutRelightingAfterClearOrRelaunch() {
        var ledger = AgentCompletionLedger()
        let oldFinish = now.addingTimeInterval(-30)
        ledger.replace(["Codex::one": oldFinish, "Codex::two": oldFinish],
                       supersedingReports: ["Codex::one": now], now: now)
        XCTAssertFalse(ledger.isUnread("Codex::one"))
        XCTAssertTrue(ledger.isUnread("Codex::two"))
        ledger.view("Codex::one") // Viewing must not move the watermark backwards.
        ledger.replace(["Codex::one": oldFinish], now: now)
        XCTAssertFalse(ledger.isUnread("Codex::one"))
        var relaunched = AgentCompletionLedger(acknowledged: ledger.acknowledged)
        relaunched.replace(["Codex::one": oldFinish], now: now)
        XCTAssertFalse(relaunched.isUnread("Codex::one"))
        relaunched.replace(["Codex::one": now.addingTimeInterval(1)], now: now.addingTimeInterval(1))
        XCTAssertTrue(relaunched.isUnread("Codex::one"))
    }

    func testInvalidFutureReportCannotConsumeARealCompletion() {
        var ledger = AgentCompletionLedger()
        ledger.replace(["Codex::one": now], supersedingReports: ["Codex::one": now.addingTimeInterval(6)], now: now)
        XCTAssertTrue(ledger.isUnread("Codex::one"))
    }

    func testClaudeReconnectDoesNotRelightAViewedResult() {
        var ledger = AgentCompletionLedger()
        ledger.replace(["Claude::chat": now], now: now)
        ledger.view("Claude::chat")
        ledger.replace([:], now: now)
        var relaunched = AgentCompletionLedger(acknowledged: ledger.acknowledged)
        relaunched.replace(["Claude::chat": now], now: now)
        XCTAssertFalse(relaunched.isUnread("Claude::chat"))
        relaunched.replace(["Claude::chat": now.addingTimeInterval(1)], now: now.addingTimeInterval(1))
        XCTAssertTrue(relaunched.isUnread("Claude::chat"))
    }
}
