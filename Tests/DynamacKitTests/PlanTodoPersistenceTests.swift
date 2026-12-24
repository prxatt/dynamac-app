import XCTest
@testable import DynamacKit

final class PlanTodoPersistenceTests: XCTestCase {
    @MainActor
    func testCreateUpdateCompleteAndReloadPreserveFields() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("tasks.json")
        let store = PlanTodoStore(storageURL: url)
        let id = store.add("Review cut", category: "work", timeLabel: "14:00", dayKey: "2026-10-07")
        XCTAssertNil(store.writeError)
        store.update(id: id, title: "Review final cut", category: "personal", timeLabel: "15:00", dayKey: "2026-10-08")
        store.toggle(id)
        let restored = PlanTodoStore(storageURL: url)
        XCTAssertEqual(restored.items, store.items)
        XCTAssertEqual(restored.items.first?.title, "Review final cut")
        XCTAssertEqual(restored.items.first?.category, "personal")
        XCTAssertEqual(restored.items.first?.dayKey, "2026-10-08")
        XCTAssertEqual(restored.items.first?.isDone, true)
        restored.remove(id)
        XCTAssertTrue(PlanTodoStore(storageURL: url).items.isEmpty)
    }

    @MainActor
    func testFailedWriteDoesNotPublishUnsavedTask() throws {
        let blocker = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("preserve".utf8).write(to: blocker)
        defer { try? FileManager.default.removeItem(at: blocker) }
        let store = PlanTodoStore(storageURL: blocker.appendingPathComponent("tasks.json"))
        _ = store.add("Should remain a draft")
        XCTAssertTrue(store.items.isEmpty)
        XCTAssertNotNil(store.writeError)
        XCTAssertEqual(try Data(contentsOf: blocker), Data("preserve".utf8))
    }

    @MainActor
    func testMalformedTaskFileCannotBeOverwrittenByEmptyStore() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let original = Data("{damaged".utf8)
        try original.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let store = PlanTodoStore(storageURL: url)
        _ = store.add("Do not overwrite existing tasks")
        XCTAssertTrue(store.items.isEmpty)
        XCTAssertNotNil(store.writeError)
        XCTAssertEqual(try Data(contentsOf: url), original)
    }
    @MainActor
    func testEditAndCompletionCommitTogetherAndFailedEditPreservesBoth() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("tasks.json")
        let store = PlanTodoStore(storageURL: url)
        let id = store.add("First draft")
        store.update(id: id, title: "Approved cut", isDone: true)
        let committed = store.items
        XCTAssertEqual(PlanTodoStore(storageURL: url).items, committed)
        XCTAssertEqual(committed.first?.title, "Approved cut")
        XCTAssertEqual(committed.first?.isDone, true)
        // A directory at the target file path makes the next atomic replacement fail.
        try FileManager.default.removeItem(at: url)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        store.update(id: id, title: "Unsaved edit", isDone: false)
        XCTAssertNotNil(store.writeError)
        XCTAssertEqual(store.items, committed)
    }

}
