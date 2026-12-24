import XCTest
@testable import DynamacKit

final class AgentContextReadingTests: XCTestCase {
    func testRejectsQuotaBatteryAndAmbiguousUsage() {
        for label in ["Battery 87%", "Usage: 42%", "Remaining: 25%", "Weekly quota 25% context remaining", "Account context 62%", "context 101%"] {
            XCTAssertNil(AgentContextReading.parse(label), label)
        }
    }

    func testContextRemainingHasCorrectDirection() throws {
        let reading = try XCTUnwrap(AgentContextReading.parse("Context window: 25% remaining"))
        XCTAssertEqual(reading.percentUsed, 75)
        XCTAssertEqual(reading.headline, "25% context left")
        XCTAssertEqual(AgentContextReading.parse("62% of context used")?.percentUsed, 62)
    }

    func testExplicitTokenUnitsAndBounds() {
        XCTAssertEqual(AgentContextReading.parse("128k tokens left")?.headline, "128k tokens left")
        XCTAssertEqual(AgentContextReading.parse("40k / 200k tokens")?.percentUsed, 20)
        XCTAssertEqual(AgentContextReading.parse("1,000 of 2,000 tokens")?.percentUsed, 50)
        XCTAssertNil(AgentContextReading.parse("100 / 0 tokens"))
        XCTAssertNil(AgentContextReading.parse("300k / 200k tokens"))
        XCTAssertNil(AgentContextReading.parse("1 / 2 GB"))
    }
    func testReportedPercentAgreesWithRemainingDirectionAndRejectsQuota() {
        XCTAssertEqual(AgentContextReading.reported(percentUsed: 75, label: "25% context left")?.percentUsed, 75)
        XCTAssertNil(AgentContextReading.reported(percentUsed: 25, label: "25% context left"))
        XCTAssertNil(AgentContextReading.reported(percentUsed: 20, label: "40k / 100k tokens"))
        XCTAssertNil(AgentContextReading.reported(percentUsed: 25, label: "Weekly quota 25%"))
        XCTAssertNil(AgentContextReading.reported(percentUsed: -1, label: nil))
        XCTAssertEqual(AgentContextReading.reported(percentUsed: nil, label: "128k tokens left")?.headline, "128k tokens left")
        XCTAssertEqual(AgentContextReading.reported(percentUsed: 62, label: nil)?.headline, "62% context")
    }

}

final class AgentMeasuredContextTests: XCTestCase {
    func testMeasuredTokenSizeKeepsNoPercentage() {
        let reading = AgentContextReading.reported(percentUsed: nil, label: "142k tokens in context")
        XCTAssertEqual(reading?.headline, "142k tokens in context")
        XCTAssertNil(reading?.percentUsed)
        XCTAssertNil(AgentContextReading.parse("0 tokens in context"))
        XCTAssertNil(AgentContextReading.parse("142k tokens in context, weekly 40%"))
    }
}
