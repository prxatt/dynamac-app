import XCTest
@testable import DynamacKit

final class CodexAccountUsageTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private func window(_ minutes: Int, used: Any = 18) -> [String: Any] {
        ["usedPercent": used, "windowDurationMins": minutes, "resetsAt": now.timeIntervalSince1970 + 600]
    }
    private func response(_ bucket: [String: Any], resets: Any = NSNull()) -> [String: Any] {
        ["rateLimitsByLimitId": ["codex": bucket], "rateLimitResetCredits": resets]
    }
    func testRealWindowsUseDurationAndKeepContextSeparate() {
        let value = CodexAccountUsagePayload.fromAPI(response(["primary": window(10_080), "secondary": window(300, used: 2)]), now: now)
        XCTAssertEqual(value.fiveHour?.remainingPercent, 98)
        XCTAssertEqual(value.weekly?.remainingPercent, 82)
        XCTAssertEqual(value.fiveHour?.resetsAt, now.addingTimeInterval(600))
        XCTAssertTrue(value.isFresh(now: now))
        XCTAssertFalse(value.isFresh(now: now.addingTimeInterval(46)))
        XCTAssertFalse(value.isFresh(now: now.addingTimeInterval(-3)))
    }
    func testSpecificModelBucketCannotImpersonateAccount() {
        let value = CodexAccountUsagePayload.fromAPI(["rateLimitsByLimitId": ["codex_other": ["primary": window(300)]],
            "rateLimits": ["limitId": "codex", "primary": window(300)]], now: now)
        XCTAssertEqual(value.status, .unavailable)
        let legacy = CodexAccountUsagePayload.fromAPI(["rateLimits": ["limitId": "codex", "primary": window(300)]], now: now)
        XCTAssertEqual(legacy.fiveHour?.remainingPercent, 82)
    }
    func testMissingAndInvalidMeasurementsAreUnknownRatherThanZero() {
        for used: Any in [true, -1, 101, Double.nan] {
            XCTAssertNil(CodexAccountUsagePayload.fromAPI(response(["primary": window(300, used: used)]), now: now).fiveHour)
        }
        let value = CodexAccountUsagePayload.fromAPI(response(["primary": window(60)]), now: now)
        XCTAssertNil(value.fiveHour)
        XCTAssertNil(value.weekly)
        XCTAssertNil(value.creditBalance)
        XCTAssertNil(value.availableResets)
    }
    func testBankedCountIsAuthoritativeAndOnlyAvailableFutureExpiriesSurvive() {
        let resets: [String: Any] = ["availableCount": 7, "credits": [
            ["id": "private-reset-id", "status": "available", "expiresAt": now.timeIntervalSince1970 + 200],
            ["status": "available", "expiresAt": now.timeIntervalSince1970 + 100],
            ["status": "consumed", "expiresAt": now.timeIntervalSince1970 + 300],
            ["status": "available", "expiresAt": now.timeIntervalSince1970 - 1]]]
        let value = CodexAccountUsagePayload.fromAPI(response([:], resets: resets), now: now)
        XCTAssertEqual(value.availableResets, 7)
        XCTAssertEqual(value.resetExpiries, [now.addingTimeInterval(100), now.addingTimeInterval(200)])
        XCTAssertFalse(value.json.contains("private-reset-id"))
    }
    func testZeroResetsAndAbsentDetailsAreDistinct() {
        let unknown = CodexAccountUsagePayload.fromAPI(response([:]), now: now)
        XCTAssertNil(unknown.availableResets)
        let zero = CodexAccountUsagePayload.fromAPI(response([:], resets: ["availableCount": 0, "credits": NSNull()]), now: now)
        XCTAssertEqual(zero.availableResets, 0)
        XCTAssertEqual(zero.resetExpiries, [])
        let banked = CodexAccountUsagePayload.fromAPI(response([:], resets: ["availableCount": 2, "credits": NSNull()]), now: now)
        XCTAssertEqual(banked.availableResets, 2)
        XCTAssertEqual(banked.resetExpiries, [])
    }
    func testCreditBalancePreservesRealUnitsWithoutInventedCurrencyOrExpiry() {
        let value = CodexAccountUsagePayload.fromAPI(response(["credits": ["balance": "012.50", "unlimited": false]]), now: now)
        XCTAssertEqual(value.creditBalance, "12.5")
        XCTAssertEqual(value.resetExpiries, [])
        for raw in ["-1", "$10", "NaN", "12oops", "1e2"] {
            XCTAssertNil(CodexAccountUsagePayload.fromAPI(response(["credits": ["balance": raw]]), now: now).creditBalance)
        }
        XCTAssertTrue(CodexAccountUsagePayload.fromAPI(response(["credits": ["unlimited": true]]), now: now).unlimitedCredits)
    }
    func testWireRoundTripAndInvalidOrOversizedReply() {
        let value = CodexAccountUsagePayload.fromAPI(response(["primary": window(300)]), now: now)
        XCTAssertEqual(CodexAccountUsagePayload.decode(value.json), value)
        XCTAssertNil(CodexAccountUsagePayload.decode(String(repeating: " ", count: 16_385)))
        var invalid = value
        invalid.fiveHour?.durationMinutes = 60
        XCTAssertNil(CodexAccountUsagePayload.decode(invalid.json))
        invalid = value
        invalid.availableResets = -1
        XCTAssertNil(CodexAccountUsagePayload.decode(invalid.json))
    }

    func testOrbRimUsesRealAllowanceAndWarnsOnlyAtLimit() {
        let ordinary = CodexAccountUsagePayload.fromAPI(response(["primary": window(300, used: 99)]), now: now)
        XCTAssertEqual(ordinary.fiveHourRemainingFraction(now: now), 0.01)
        XCTAssertFalse(ordinary.hasReachedLimit(now: now))
        let limited = CodexAccountUsagePayload.fromAPI(response(["primary": window(300, used: 100)]), now: now)
        XCTAssertEqual(limited.fiveHourRemainingFraction(now: now), 0)
        XCTAssertTrue(limited.hasReachedLimit(now: now))
        let weekly = CodexAccountUsagePayload.fromAPI(response(["secondary": window(10_080, used: 100)]), now: now)
        XCTAssertNil(weekly.fiveHourRemainingFraction(now: now))
        XCTAssertTrue(weekly.hasReachedLimit(now: now))
        XCTAssertNil(limited.fiveHourRemainingFraction(now: now.addingTimeInterval(46)))
        XCTAssertFalse(limited.hasReachedLimit(now: now.addingTimeInterval(46)))
        var pending = limited
        pending.fiveHour?.resetsAt = now
        XCTAssertNil(pending.fiveHourRemainingFraction(now: now))
        XCTAssertFalse(pending.hasReachedLimit(now: now))
    }
}
