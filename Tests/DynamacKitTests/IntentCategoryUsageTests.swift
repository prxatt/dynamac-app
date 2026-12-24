import XCTest
@testable import DynamacKit

final class IntentCategoryUsageTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func testRelevantRecentAndFrequentCategoriesRiseAboveUnusedChoices() {
        let ids = ["unused", "recent", "common", "relevant"]
        let history = ["recent": IntentCategoryUsage.Entry(count: 1, lastUsed: now)]
        let ranked = IntentCategoryUsage.ranked(ids, relevant: "relevant", history: history, existing: ["common": 12], now: now)
        XCTAssertEqual(ranked, ["relevant", "recent", "common", "unused"])
        XCTAssertEqual(IntentCategoryUsage.ranked(ids, relevant: nil, history: [:], now: now), ids)
    }
    func testOldHistoryDecaysAndDoesNotDisplaceRecentUse() {
        let history = ["old": IntentCategoryUsage.Entry(count: 2, lastUsed: now.addingTimeInterval(-90 * 86_400)), "new": .init(count: 1, lastUsed: now)]
        XCTAssertEqual(IntentCategoryUsage.ranked(["old", "new"], relevant: nil, history: history, now: now), ["new", "old"])
    }
    func testLocalHistoryRoundTripAndMalformedRecovery() throws {
        let suite = "DynaMac.CategoryTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        IntentCategoryUsage.record("custom-video", now: now, defaults: defaults)
        IntentCategoryUsage.record("custom-video", now: now, defaults: defaults)
        XCTAssertEqual(IntentCategoryUsage.load(defaults: defaults)["custom-video"]?.count, 2)
        defaults.set(Data("broken".utf8), forKey: "dynamac.categoryUsage.v1")
        XCTAssertTrue(IntentCategoryUsage.load(defaults: defaults).isEmpty)
    }
}
