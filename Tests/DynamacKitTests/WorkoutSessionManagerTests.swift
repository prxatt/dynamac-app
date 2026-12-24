import XCTest
@testable import DynamacKit

@MainActor
final class WorkoutSessionManagerTests: XCTestCase {
    func testInitialState() {
        let manager = WorkoutSessionManager()
        XCTAssertFalse(manager.isActive)
        XCTAssertFalse(manager.isPostRun)
        XCTAssertEqual(manager.elapsedSeconds, 0)
    }

    func testStartActivatesSession() {
        let manager = WorkoutSessionManager()
        manager.start()
        XCTAssertTrue(manager.isActive)
        XCTAssertFalse(manager.isPostRun)
        XCTAssertEqual(manager.elapsedSeconds, 0)
    }

    func testStartWhileActiveIsIgnored() {
        let manager = WorkoutSessionManager()
        manager.start()
        manager.postRunNotes = "should survive a redundant start"
        manager.start()
        XCTAssertTrue(manager.isActive)
        XCTAssertEqual(manager.postRunNotes, "should survive a redundant start")
    }

    func testStopMovesToPostRun() {
        let manager = WorkoutSessionManager()
        manager.start()
        manager.stop()
        XCTAssertFalse(manager.isActive)
        XCTAssertTrue(manager.isPostRun)
    }

    func testStopWithoutActiveSessionDoesNothing() {
        let manager = WorkoutSessionManager()
        manager.stop()
        XCTAssertFalse(manager.isActive)
        XCTAssertFalse(manager.isPostRun)
    }

    func testResetClearsEverything() {
        let manager = WorkoutSessionManager()
        manager.start()
        manager.stop()
        manager.postRunNotes = "great run"
        manager.reset()
        XCTAssertFalse(manager.isActive)
        XCTAssertFalse(manager.isPostRun)
        XCTAssertEqual(manager.elapsedSeconds, 0)
        XCTAssertEqual(manager.postRunNotes, "")
    }

    func testTimerTicksWhileActive() async throws {
        let manager = WorkoutSessionManager()
        manager.start()
        try await Task.sleep(for: .milliseconds(1200))
        XCTAssertGreaterThanOrEqual(manager.elapsedSeconds, 1)
        manager.stop()
        let frozen = manager.elapsedSeconds
        try await Task.sleep(for: .milliseconds(1100))
        XCTAssertEqual(manager.elapsedSeconds, frozen, "timer must stop with the session")
    }

    func testElapsedFormatting() {
        XCTAssertEqual(WorkoutSessionManager.format(seconds: 0), "00:00")
        XCTAssertEqual(WorkoutSessionManager.format(seconds: 59), "00:59")
        XCTAssertEqual(WorkoutSessionManager.format(seconds: 61), "01:01")
        XCTAssertEqual(WorkoutSessionManager.format(seconds: 3600), "1:00:00")
        XCTAssertEqual(WorkoutSessionManager.format(seconds: 3725), "1:02:05")
        XCTAssertEqual(WorkoutSessionManager.format(seconds: -5), "00:00")
    }
}
