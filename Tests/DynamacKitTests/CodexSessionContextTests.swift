import XCTest
@testable import DynamacKit

final class CodexSessionContextTests: XCTestCase {
    private let id = "01a1172d-4aa6-74f1-b973-208047db1f0d"
    private let other = "01a1172d-4aa6-74f1-b973-208047db1f001"
    private let workspace = "/tmp/dynamac-context-fixture"
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func stamp(_ age: TimeInterval = 0) -> String {
        ISO8601DateFormatter().string(from: now.addingTimeInterval(-age))
    }
    private func token(used: Any = 40, capacity: Any = 100, age: TimeInterval = 0) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["type": "event_msg", "timestamp": stamp(age),
            "payload": ["type": "token_count", "info": ["last_token_usage": ["total_tokens": used],
                "total_token_usage": ["total_tokens": 9_999_999], "model_context_window": capacity]]])
    }
    private func data(_ text: String) -> Data { Data(text.utf8) }

    func testLatestContextIsUsedRatherThanLifetimeOrQuota() throws {
        let reading = try XCTUnwrap(CodexSessionContext.parse([try token()], now: now))
        XCTAssertEqual(reading.used, 40)
        XCTAssertEqual(reading.percentUsed, 40)
        XCTAssertEqual(reading.label, "60 tokens left")
        let quota = data("{\"type\":\"event_msg\",\"payload\":{\"type\":\"token_count\",\"info\":null,\"rate_limits\":{\"used_percent\":99}}}")
        XCTAssertEqual(CodexSessionContext.parse([try token(), quota], now: now), reading)
        XCTAssertNil(CodexSessionContext.parse([quota], now: now))
    }

    func testCompactionInvalidatesOldContextUntilNewTokenReading() throws {
        let compacted = data("{\"type\":\"compacted\",\"payload\":{}}")
        XCTAssertNil(CodexSessionContext.parse([try token(), compacted], now: now))
        XCTAssertEqual(CodexSessionContext.parse([try token(), compacted, try token(used: 10)], now: now)?.used, 10)
        let notice = data("{\"type\":\"event_msg\",\"payload\":{\"type\":\"context_compacted\"}}")
        XCTAssertNil(CodexSessionContext.parse([try token(), notice], now: now))
    }

    func testInvalidReplacementDoesNotResurrectAnOlderNumber() throws {
        for (used, capacity) in [(true as Any, 100 as Any), (40.5, 100), (-1, 100), (101, 100), (40, 0)] {
            XCTAssertNil(CodexSessionContext.parse([try token(), try token(used: used, capacity: capacity)], now: now))
        }
        XCTAssertNil(CodexSessionContext.parse([try token(age: 121)], now: now))
        XCTAssertNil(CodexSessionContext.parse([try token(age: -6)], now: now))
        XCTAssertEqual(CodexSessionContext.parse([try token(age: 120)], now: now)?.used, 40)
    }

    private func fixture(_ body: (URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("dynamac-context-test-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try body(root)
    }
    private func log(_ root: URL, suffix: String = "", metaID: String? = nil, cwd: String? = nil,
                     records: [Data]? = nil, modified: Date? = nil) throws -> URL {
        let url = root.appendingPathComponent("rollout-test-\(id)\(suffix).jsonl")
        let meta = try JSONSerialization.data(withJSONObject: ["type": "session_meta",
            "payload": ["id": metaID ?? id, "cwd": cwd ?? workspace]])
        var contents = meta + data("\n")
        for record in try records ?? [token()] { contents += record + data("\n") }
        try contents.write(to: url)
        if let modified { try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path) }
        return url
    }
    private func status(session: String? = nil, extra: [String: Any] = [:], age: TimeInterval = 0) throws -> String {
        var entry: [String: Any] = ["task": "Fixture", "workspace": workspace, "updatedAt": stamp(age), "live": true]
        entry.merge(extra) { _, new in new }
        return String(decoding: try JSONSerialization.data(withJSONObject: ["agents": ["Codex::\(session ?? id)": entry]]), as: UTF8.self)
    }

    func testExactSessionAndWorkspaceProduceBoundedTelemetryPayload() throws {
        try fixture { root in
            _ = try log(root)
            let raw = CodexSessionContext.enrich(try status(), sessionsRoot: root, now: now, locationTTL: 0)
            let entry = try XCTUnwrap(AgentStatusPayload.decode(raw)?.agents["Codex::\(id)"])
            XCTAssertEqual(entry.resolvedPercent, 40)
            XCTAssertEqual(entry.resolvedLabel, "60 tokens left")
            XCTAssertEqual(entry.usageSource, "codexSession")
            XCTAssertEqual(entry.usageDate, now)
            XCTAssertFalse(raw.contains("9999999"))
        }
    }

    func testWorkspaceOnlyDifferentThreadAndExplicitReadingsArePreserved() throws {
        try fixture { root in
            _ = try log(root)
            for raw in [try status(session: workspace), try status(session: other), try status(age: 121),
                        try status(extra: ["usagePercent": 25]), try status(extra: ["usageLabel": "Weekly quota 25%"]),
                        try status(extra: ["usage_percent": 25])] {
                let output = CodexSessionContext.enrich(raw, sessionsRoot: root, now: now, locationTTL: 0)
                let entry = try XCTUnwrap(AgentStatusPayload.decode(output)?.agents.values.first)
                XCTAssertNil(entry.usageSource)
            }
        }
    }

    func testFilenameAloneCannotClaimAThreadOrAnotherWorkspace() throws {
        try fixture { root in
            _ = try log(root, metaID: other)
            XCTAssertNil(AgentStatusPayload.decode(CodexSessionContext.enrich(try status(), sessionsRoot: root, now: now, locationTTL: 0))?.agents.values.first?.usageSource)
            _ = try log(root, cwd: "/tmp/another-project")
            XCTAssertNil(AgentStatusPayload.decode(CodexSessionContext.enrich(try status(), sessionsRoot: root, now: now, locationTTL: 0))?.agents.values.first?.usageSource)
        }
    }

    func testNewestResumedFileWinsAndEmptyResumeCannotBorrowOldUsage() throws {
        try fixture { root in
            _ = try log(root, modified: now.addingTimeInterval(-20))
            _ = try log(root, suffix: "_resume", records: [try token(used: 20)], modified: now)
            let current = CodexSessionContext.enrich(try status(), sessionsRoot: root, now: now, locationTTL: 0)
            XCTAssertEqual(AgentStatusPayload.decode(current)?.agents.values.first?.resolvedPercent, 20)
            _ = try log(root, suffix: "_resume", records: [], modified: now)
            let empty = CodexSessionContext.enrich(try status(), sessionsRoot: root, now: now, locationTTL: 0)
            XCTAssertNil(AgentStatusPayload.decode(empty)?.agents.values.first?.usageSource)
        }
    }

    func testSymlinksAndAmbiguousResumeDatesDoNotChooseAnArbitraryFile() throws {
        try fixture { root in
            let first = try log(root, modified: now)
            _ = try log(root, suffix: "_resume", modified: now)
            XCTAssertNil(AgentStatusPayload.decode(CodexSessionContext.enrich(try status(), sessionsRoot: root, now: now, locationTTL: 0))?.agents.values.first?.usageSource)
            try FileManager.default.removeItem(at: first)
            try FileManager.default.createSymbolicLink(at: first, withDestinationURL: root.appendingPathComponent("missing"))
            // The regular resume is still independently valid; a symlink cannot supply its data.
            XCTAssertEqual(AgentStatusPayload.decode(CodexSessionContext.enrich(try status(), sessionsRoot: root, now: now, locationTTL: 0))?.agents.values.first?.resolvedPercent, 40)
        }
    }
}
