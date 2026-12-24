import XCTest
@testable import DynamacKit

final class ClaudeContextWindowTests: XCTestCase {
    func testAutomaticShowsAPercentageOnlyOncePastTwoHundredThousand() {
        XCTAssertNil(ClaudeContextWindow.auto.percentUsed(tokens: 150_000), "150K could be 75% of 200K or 15% of 1M")
        XCTAssertEqual(ClaudeContextWindow.auto.percentUsed(tokens: 674_000), 67)
        XCTAssertEqual(ClaudeContextWindow.auto.percentUsed(tokens: 2_000_000), 100)
        XCTAssertNil(ClaudeContextWindow.auto.percentUsed(tokens: 0))
    }

    func testStatedWindowsGiveExactPercentages() {
        XCTAssertEqual(ClaudeContextWindow.k200.percentUsed(tokens: 150_000), 75)
        XCTAssertNil(ClaudeContextWindow.k200.percentUsed(tokens: 300_000), "past 200K the stated window is wrong, not 100%")
        XCTAssertEqual(ClaudeContextWindow.m1.percentUsed(tokens: 150_000), 15)
    }
}
