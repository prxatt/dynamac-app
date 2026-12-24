import XCTest
@testable import DynamacKit

final class AgentReplyGateTests: XCTestCase {
    @MainActor
    func testSuccessfulReplyCancelsDeadlineAndIgnoresDuplicate() async throws {
        var timedOut = 0
        let value = await AgentReplyGate<Bool>.read(timeout: .milliseconds(20), fallback: false,
            onTimeout: { timedOut += 1 }) { reply in
                reply(true)
                reply(false)
            }
        XCTAssertTrue(value)
        try await Task.sleep(for: .milliseconds(40))
        XCTAssertEqual(timedOut, 0)
    }

    @MainActor
    func testMissingReplyTimesOutAndLateReplyCannotCompleteAgain() async throws {
        var timedOut = 0
        var callback: (@Sendable (String?) -> Void)?
        let value = await AgentReplyGate<String?>.read(timeout: .milliseconds(20), fallback: nil,
            onTimeout: { timedOut += 1 }) { callback = $0 }
        XCTAssertNil(value)
        XCTAssertEqual(timedOut, 1)
        callback?("late result")
        callback?(nil)
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(timedOut, 1)
    }

    @MainActor
    func testErrorWinsOverLateSuccessWithoutTriggeringTimeoutInvalidation() async throws {
        var timedOut = 0
        let value = await AgentReplyGate<AgentWindowBridgePayload>.read(timeout: .milliseconds(20),
            fallback: .init(status: .timedOut), onTimeout: { timedOut += 1 }) { reply in
                reply(.init(status: .unavailable))
                reply(.init(status: .ready))
            }
        XCTAssertEqual(value.status, .unavailable)
        try await Task.sleep(for: .milliseconds(40))
        XCTAssertEqual(timedOut, 0)
    }

    @MainActor
    func testNewReadRecoversAfterPreviousReadTimedOut() async {
        let expired = await AgentReplyGate<Bool>.read(timeout: .milliseconds(10), fallback: false) { _ in }
        let recovered = await AgentReplyGate<Bool>.read(fallback: false) { $0(true) }
        XCTAssertFalse(expired)
        XCTAssertTrue(recovered)
    }
}
