import XCTest
@testable import DynamacKit

final class AgentContextSelectionTests: XCTestCase {
    private let reading = AgentContextReading(headline: "25% context left", percentUsed: 75)

    func testUnknownSessionDoesNotBorrowAnotherWindowsContext() {
        var calls = 0
        let value = AgentContextSelection.current(hostRunning: true, sessionReadings: [nil] as [AgentContextReading?]) {
            calls += 1; return reading
        }
        XCTAssertNil(value)
        XCTAssertEqual(calls, 0)
    }

    func testMultipleSessionsDoNotProduceArbitraryToolWideContext() {
        let value = AgentContextSelection.current(hostRunning: true, sessionReadings: [reading, reading]) { reading }
        XCTAssertNil(value)
    }

    func testQuitHostWithFreshMCPReportCannotExposeContext() {
        var calls = 0
        let value = AgentContextSelection.current(hostRunning: false, sessionReadings: [reading]) {
            calls += 1; return reading
        }
        XCTAssertNil(value)
        XCTAssertEqual(calls, 0)
    }

    func testExplicitSessionReadingWinsAndClearingItRechecksCurrentWindowAccess() {
        XCTAssertEqual(AgentContextSelection.current(hostRunning: true, sessionReadings: [reading]) { nil }, reading)
        for status in [AgentWindowBridgePayload.Status.permissionRequired, .timedOut, .busy, .unavailable] {
            let current = AgentWindowBridgePayload(status: status)
            XCTAssertNil(AgentContextSelection.current(hostRunning: true, sessionReadings: []) {
                current.unambiguousContext(for: "Codex")
            })
        }
    }
}
