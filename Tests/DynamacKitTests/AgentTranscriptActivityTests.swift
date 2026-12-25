import XCTest
@testable import DynamacKit

final class AgentTranscriptActivityTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func claude(_ lines: [String], age: TimeInterval) -> Bool {
        AgentTranscriptActivity.isLive(kind: .claude, lines: lines, modified: now.addingTimeInterval(-age), now: now)
    }

    func testClaudeFinishedTurnIsNotLive() {
        XCTAssertFalse(claude([#"{"type":"assistant","message":{"stop_reason":"end_turn"}}"#, #"{"type":"attachment","cwd":"/a/b"}"#], age: 2))
    }

    func testClaudeToolUseAndPromptsAreLiveEvenWhenQuietForAWhile() {
        XCTAssertTrue(claude([#"{"type":"assistant","message":{"stop_reason":"tool_use"}}"#], age: 90))
        XCTAssertTrue(claude([#"{"type":"user","message":{}}"#], age: 5))
        XCTAssertTrue(claude([#"{"type":"assistant","message":{}}"#, #"{"type":"api-request"}"#], age: 40))
    }

    func testClaudeAbandonedOrInterruptedIsNotLive() {
        XCTAssertFalse(claude([#"{"type":"user","message":{}}"#], age: 400))
        XCTAssertFalse(claude([#"{"type":"user","message":{"content":"[Request interrupted by user]"}}"#], age: 3))
        XCTAssertFalse(claude([#"{"type":"system","subtype":"turn_duration"}"#], age: 1))
    }

    func testCodexCompleteIsIdleAndOtherEventsAreLive() {
        func codex(_ lines: [String], age: TimeInterval) -> Bool {
            AgentTranscriptActivity.isLive(kind: .codex, lines: lines, modified: now.addingTimeInterval(-age), now: now)
        }
        let done = [#"{"type":"event_msg","payload":{"type":"task_complete"}}"#, #"{"type":"event_msg","payload":{"type":"token_count"}}"#]
        XCTAssertFalse(codex(Array(done.reversed()), age: 1))
        XCTAssertTrue(codex([#"{"type":"event_msg","payload":{"type":"task_started"}}"#, #"{"type":"event_msg","payload":{"type":"token_count"}}"#], age: 4))
        XCTAssertFalse(codex([#"{"type":"event_msg","payload":{"type":"agent_message"}}"#], age: 300))
    }

    func testCursorUsesRecencyOnly() {
        XCTAssertTrue(AgentTranscriptActivity.isLive(kind: .cursor, lines: [], modified: now.addingTimeInterval(-5), now: now))
        XCTAssertFalse(AgentTranscriptActivity.isLive(kind: .cursor, lines: [], modified: now.addingTimeInterval(-60), now: now))
    }

    func testProjectNameComesFromWorkingDirectory() {
        XCTAssertEqual(AgentTranscriptActivity.project(kind: .claude, lines: [#"{"type":"attachment","cwd":"/Users/x/Desktop/DynaMac"}"#]), "DynaMac")
    }

    func testTranscriptBeatsStaleReportButNotNeedsYou() {
        XCTAssertEqual(AgentLifecyclePolicy.resolve(reportedLive: false, reportedState: .idle, updatedAt: now, activityHint: false, transcriptLive: true, now: now), .thinking)
        XCTAssertEqual(AgentLifecyclePolicy.resolve(reportedLive: nil, reportedState: .needsYou, updatedAt: now, activityHint: false, transcriptLive: true, now: now), .needsYou)
    }

    func testFinishedTranscriptClearsAStuckWorkingReport() {
        XCTAssertEqual(AgentLifecyclePolicy.resolve(reportedLive: true, reportedState: .working, updatedAt: now, activityHint: false,
                                                   transcriptLive: false, transcriptFinished: true, now: now), .idle)
        XCTAssertEqual(AgentLifecyclePolicy.resolve(reportedLive: true, reportedState: .needsYou, updatedAt: now, activityHint: false,
                                                   transcriptLive: false, transcriptFinished: true, now: now), .needsYou)
    }

    func testScanReadsEachSessionSeparately() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let dir = home.appendingPathComponent(".claude/projects/-x-DynaMac")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try (#"{"type":"user","cwd":"/x/DynaMac","message":{}}"# + "\n").write(to: dir.appendingPathComponent("aaa.jsonl"), atomically: true, encoding: .utf8)
        try (#"{"type":"assistant","cwd":"/x/Other","message":{"stop_reason":"end_turn"}}"# + "\n").write(to: dir.appendingPathComponent("bbb.jsonl"), atomically: true, encoding: .utf8)
        let readings = AgentTranscriptActivity.scanRecent(kind: .claude, home: home)
        XCTAssertEqual(readings.count, 2)
        XCTAssertEqual(readings.first { $0.sessionID == "aaa" }?.isLive, true)
        XCTAssertEqual(readings.first { $0.sessionID == "bbb" }?.isLive, false)
        XCTAssertTrue(AgentTranscriptActivity.scanRecent(kind: .codex, home: home).isEmpty)
        let decoded = AgentTranscriptActivity.decode(AgentTranscriptActivity.encode([.claude: readings]))
        XCTAssertEqual(decoded[.claude]?.count, 2)
        try? FileManager.default.removeItem(at: home)
    }
}
