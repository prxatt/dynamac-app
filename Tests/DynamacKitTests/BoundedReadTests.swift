import XCTest
@testable import DynamacKit

final class BoundedReadTests: XCTestCase {
    func testReadsSmallFilesAndRefusesLargeOnes() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("bounded-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(repeating: 65, count: 100).write(to: url)
        XCTAssertEqual(BoundedRead.data(at: url, maxBytes: 100)?.count, 100)
        XCTAssertNil(BoundedRead.data(at: url, maxBytes: 99))
        XCTAssertNil(BoundedRead.data(at: url.appendingPathExtension("missing"), maxBytes: 100))
    }
}
