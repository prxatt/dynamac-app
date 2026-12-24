import XCTest
@testable import DynamacKit

final class FocusMinuteBlocksTests: XCTestCase {
    func testWholeMinuteBoundariesAndCompletion() {
        let blocks = FocusMinuteBlocks(minutes: 25)
        XCTAssertEqual(blocks.count, 25)
        XCTAssertEqual(blocks.columns, 5)
        XCTAssertEqual(blocks.rows, 5)
        XCTAssertEqual(blocks.completed(secondsRemaining: 1500), 0)
        XCTAssertEqual(blocks.completed(secondsRemaining: 1441), 0)
        XCTAssertEqual(blocks.completed(secondsRemaining: 1440), 1)
        XCTAssertEqual(blocks.completed(secondsRemaining: 1380), 2)
        XCTAssertEqual(blocks.completed(secondsRemaining: 0), 25)
        XCTAssertEqual(blocks.completed(secondsRemaining: -20), 25)
        XCTAssertEqual(blocks.completed(secondsRemaining: 99999), 0)
    }

    func testAllDurationsHaveExactlyOneCellPerMinuteAndStableUniqueOrder() {
        for minutes in [5, 25, 30, 60, 240] {
            let blocks = FocusMinuteBlocks(minutes: minutes)
            for seed in 0..<4 {
                let order = blocks.completionOrder(seed: seed)
                XCTAssertEqual(order.count, minutes)
                XCTAssertEqual(Set(order), Set(0..<minutes))
                XCTAssertEqual(order, blocks.completionOrder(seed: seed))
                XCTAssertEqual(blocks.completed(secondsRemaining: minutes * 60 - 60), 1)
            }
        }
        let blocks = FocusMinuteBlocks(minutes: 25)
        XCTAssertNotEqual(blocks.completionOrder(seed: 0), blocks.completionOrder(seed: 1))
    }
    func testViewportLayoutSpansWidthAndKeepsSquaresInsideHeight() {
        for count in [5, 25, 120, 240] {
            let blocks = FocusMinuteBlocks(minutes: count)
            let layout = blocks.layout(width: 254, height: 70)
            XCTAssertEqual(Double(layout.columns) * layout.side + Double(layout.columns - 1) * 3, 254, accuracy: 0.001)
            XCTAssertLessThanOrEqual(Double(layout.rows) * layout.side + Double(layout.rows - 1) * 3, 70.001)
            XCTAssertEqual(Set(blocks.completionOrder(seed: 1, layoutColumns: layout.columns)), Set(0..<count))
        }
    }

}
