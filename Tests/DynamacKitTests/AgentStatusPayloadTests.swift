import XCTest
@testable import DynamacKit

final class AgentStatusPayloadTests: XCTestCase {
    func testReusableTimestampParserKeepsPrecisionAndHandlesConcurrentReads() {
        XCTAssertEqual(AgentStatusTimestamp.parse("2023-11-14T22:13:20Z"), Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(AgentStatusTimestamp.parse("2023-11-14T22:13:20.125Z"), Date(timeIntervalSince1970: 1_700_000_000.125))
        XCTAssertNil(AgentStatusTimestamp.parse("not a date"))
        DispatchQueue.concurrentPerform(iterations: 32) { _ in
            XCTAssertEqual(AgentStatusTimestamp.parse("2023-11-14T22:13:20Z"), Date(timeIntervalSince1970: 1_700_000_000))
        }
    }
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    func testValidEmptyIsDifferentFromMalformedOrMissingAgents() {
        XCTAssertEqual(AgentStatusPayload.decode("{\"agents\":{}}")?.agents.count, 0)
        XCTAssertNil(AgentStatusPayload.decode("{\"agents\":"))
        XCTAssertNil(AgentStatusPayload.decode("{}"))
        XCTAssertNil(AgentStatusPayload.decode("{\"agents\":[]}"))
    }

    func testLastAgentClearReplacesCacheButMalformedReadRetainsLastGoodReport() throws {
        var cache = AgentStatusCache<AgentStatusPayload.Entry>()
        let report = "{\"agents\":{\"Codex::one\":{\"task\":\"Work\",\"updatedAt\":\"2023-11-14T22:13:20Z\"}}}"
        cache.replace(ifLoaded: AgentStatusPayload.decode(report)?.agents)
        XCTAssertEqual(cache.entries.count, 1)
        cache.replace(ifLoaded: AgentStatusPayload.decode("{partial")?.agents)
        XCTAssertEqual(cache.entries["Codex::one"]?.task, "Work")
        cache.replace(ifLoaded: AgentStatusPayload.decode("{\"agents\":{}}")?.agents)
        XCTAssertTrue(cache.entries.isEmpty)
    }

    func testIndependentSessionsAndLegacyUsageAliasesDecode() throws {
        let payload = try XCTUnwrap(AgentStatusPayload.decode("""
        {"agents":{
          "Codex::one":{"task":"First","live":true,"updatedAt":"2023-11-14T22:13:20.000Z","usage_percent":42},
          "Codex::two":{"task":"Second","live":false,"updatedAt":"2023-11-14T22:13:20Z","usagePercent":101}
        }}
        """))
        XCTAssertEqual(payload.agents.count, 2)
        XCTAssertEqual(payload.agents["Codex::one"]?.resolvedPercent, 42)
        XCTAssertNil(payload.agents["Codex::two"]?.resolvedPercent)
        XCTAssertEqual(payload.agents["Codex::one"]?.date, now)
        XCTAssertEqual(payload.agents["Codex::two"]?.date, now)
    }

    func testInvalidAndFutureTimestampsCannotKeepWorkLive() {
        XCTAssertFalse(AgentStatusFreshness.isFresh(.distantPast, now: now))
        XCTAssertFalse(AgentStatusFreshness.isFresh(now.addingTimeInterval(60), now: now))
    }

    func testExpiredReportIsStaleEvenWhenAnotherToolWideSignalIsActive() {
        XCTAssertEqual(resolve(live: true, age: 121, hint: true), .stale)
        XCTAssertEqual(resolve(live: true, age: 120), .thinking)
        XCTAssertFalse(AgentRunState.stale.isActivelyWorking)
    }

    func testExplicitAttentionOnlyAndExpires() {
        XCTAssertEqual(resolve(live: false, state: .needsYou, age: 0), .needsYou)
        XCTAssertEqual(resolve(live: false, state: .needsYou, age: 121), .stale)
        XCTAssertEqual(resolve(live: false, age: 0, hint: true), .idle)
    }

    func testPresenceAloneIsIdleAndDoesNotInventCompletionOrAttention() {
        XCTAssertEqual(AgentLifecyclePolicy.resolve(reportedLive: nil, updatedAt: nil, activityHint: false, now: now), .idle)
        XCTAssertEqual(AgentLifecyclePolicy.resolve(reportedLive: nil, updatedAt: nil, activityHint: true, now: now), .thinking)
    }

    func testExplicitIdleOverridesLegacyLiveFlag() {
        XCTAssertEqual(resolve(live: true, state: .idle, age: 0), .idle)
    }

    func testConfirmedFinishStaysIdleButInvalidCompletionDatesAreRejected() {
        XCTAssertEqual(resolve(live: true, state: .completed, age: 0), .idle)
        XCTAssertEqual(resolve(live: false, state: .completed, age: 240, hint: true), .idle)
        XCTAssertEqual(resolve(live: false, state: .completed, age: -60), .stale)
        XCTAssertEqual(AgentLifecyclePolicy.resolve(reportedLive: false, reportedState: .completed,
                                                   updatedAt: .distantPast, activityHint: false, now: now), .stale)
    }

    private func resolve(live: Bool, state: AgentReportedState? = nil, age: TimeInterval, hint: Bool = false) -> AgentRunState {
        AgentLifecyclePolicy.resolve(reportedLive: live, reportedState: state, updatedAt: now.addingTimeInterval(-age), activityHint: hint, now: now)
    }
}
