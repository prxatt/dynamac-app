import XCTest
@testable import DynamacKit

final class AgentWindowBridgeTests: XCTestCase {
    func testReadFailuresDoNotInventAccessibilityRevocation() {
        for status in [AgentWindowBridgePayload.Status.busy, .timedOut, .unavailable] {
            XCTAssertTrue(status.accessibilityTrust(previous: true))
            XCTAssertFalse(status.accessibilityTrust(previous: false))
        }
        XCTAssertFalse(AgentWindowBridgePayload.Status.permissionRequired.accessibilityTrust(previous: true))
        XCTAssertTrue(AgentWindowBridgePayload.Status.ready.accessibilityTrust(previous: false))
    }
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func payload(windows: [AgentWindowBridgePayload.Window] = [.init(title: "DynaMac", isGenerating: false, contextLabel: "25% context remaining")]) -> AgentWindowBridgePayload {
        .init(status: .ready, observedAt: now, hosts: [.init(tool: "Codex", bundleIdentifier: "com.openai.codex", pid: 123, windows: windows)])
    }
    private func decode(_ value: AgentWindowBridgePayload) throws -> AgentWindowBridgePayload? {
        AgentWindowBridgePayload.decode(String(decoding: try JSONEncoder().encode(value), as: UTF8.self), now: now)
    }
    func testExplicitContextSurvivesWireAndKeepsDirection() throws {
        let value = try XCTUnwrap(decode(payload()))
        XCTAssertEqual(value.unambiguousContext(for: "Codex", now: now)?.percentUsed, 75)
    }
    func testMultipleWindowsOrHostsNeverProduceToolContext() {
        var value = payload()
        value.hosts[0].windows.append(.init(title: "Another task", isGenerating: true, contextLabel: "62% context"))
        XCTAssertNil(value.unambiguousContext(for: "Codex", now: now))
        value = payload()
        var second = value.hosts[0]; second.pid = 456; value.hosts.append(second)
        XCTAssertNil(value.unambiguousContext(for: "Codex", now: now))
    }
    func testExpiredAndFutureReadingsAreRejected() throws {
        var value = payload(); value.observedAt = now.addingTimeInterval(-11)
        XCTAssertNil(try decode(value)); XCTAssertNil(value.unambiguousContext(for: "Codex", now: now))
        value.observedAt = now.addingTimeInterval(3)
        XCTAssertNil(try decode(value))
    }
    func testUnknownTargetAndDuplicatePIDAreRejected() throws {
        var value = payload(); value.hosts[0].bundleIdentifier = "com.apple.Safari"
        XCTAssertNil(try decode(value))
        value = payload(); value.hosts.append(value.hosts[0])
        XCTAssertNil(try decode(value))
        value = payload(); value.hosts[0].tool = "Cursor"
        XCTAssertNil(try decode(value))
    }
    func testMalformedOversizedAndUnsupportedWireAreRejected() throws {
        XCTAssertNil(AgentWindowBridgePayload.decode("not JSON", now: now))
        XCTAssertNil(AgentWindowBridgePayload.decode(String(repeating: " ", count: 32_769), now: now))
        var value = payload(); value.version = 2
        XCTAssertNil(try decode(value))
        value = payload(); value.hosts[0].windows[0].title = String(repeating: "x", count: 241)
        XCTAssertNil(try decode(value))
    }
    func testPermissionLossTimeoutAndBusyCarryNoReadings() throws {
        for status in [AgentWindowBridgePayload.Status.permissionRequired, .timedOut, .busy, .unavailable] {
            var value = payload(); value.status = status
            XCTAssertNil(try decode(value))
            value.hosts = []
            XCTAssertNotNil(try decode(value))
            XCTAssertNil(value.unambiguousContext(for: "Codex", now: now))
        }
    }
    func testQuotaCannotCrossWireAsContext() throws {
        var value = payload(); value.hosts[0].windows[0].contextLabel = "Weekly quota 25% remaining"
        XCTAssertNil(try decode(value))
    }
    func testIncompleteOrConflictingScansDoNotChooseArbitraryContext() {
        XCTAssertNil(AgentWindowBridgePayload.contextLabel(from: ["25% context"], complete: false))
        XCTAssertNil(AgentWindowBridgePayload.contextLabel(from: ["25% context", "62% context"], complete: true))
        XCTAssertEqual(AgentWindowBridgePayload.contextLabel(from: ["Battery 87%", "25% context", "25% context"], complete: true), "25% context")
        XCTAssertNil(AgentWindowBridgePayload.contextLabel(from: ["Quota 25%", "Usage 62%"], complete: true))
    }

    func testClaudeComposerStopIsScopedAndQuotaIsSeparated() {
        XCTAssertFalse(AgentWindowScanPolicy.generationControl("Stop"))
        XCTAssertTrue(AgentWindowScanPolicy.generationControl("Stop", besideComposer: true))
        XCTAssertTrue(AgentWindowScanPolicy.generationControl("Stop response"))
        XCTAssertTrue(AgentWindowScanPolicy.isComposerInput(role: "AXTextArea", description: "Write your prompt to Claude"))
        XCTAssertFalse(AgentWindowScanPolicy.isComposerInput(role: "AXSecureTextField", description: "Prompt"))
        let label = "Usage: Context 372.6k / 1M (37%), Weekly · all models: 72%, Resets Tue 10:00 AM"
        XCTAssertEqual(AgentContextReading.parse(AgentWindowScanPolicy.contextControl(label))?.percentUsed, 37)
        XCTAssertNil(AgentContextReading.parse(AgentWindowScanPolicy.contextControl("Weekly · all models: 72%")))
    }

    func testClaudeConversationAndBrowserPreviewAreExcluded() {
        for label in ["Sidebar", "Chat messages", "Browser", "Notifications"] {
            XCTAssertTrue(AgentWindowScanPolicy.skipsClaudeSubtree(role: "AXGroup", label: label, url: nil))
        }
        XCTAssertTrue(AgentWindowScanPolicy.skipsClaudeSubtree(role: "AXWebArea", label: "", url: "http://localhost:3000"))
        XCTAssertTrue(AgentWindowScanPolicy.skipsClaudeSubtree(role: "AXWebArea", label: "", url: "https://claude.ai.evil.example"))
        XCTAssertFalse(AgentWindowScanPolicy.skipsClaudeSubtree(role: "AXWebArea", label: "", url: "https://claude.ai/new"))
    }
}
