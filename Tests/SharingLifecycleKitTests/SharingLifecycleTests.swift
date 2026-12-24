import AppKit
import XCTest
@testable import SharingLifecycleKit

@MainActor
final class SharingLifecycleTests: XCTestCase {
    private func service() -> NSSharingService {
        NSSharingService(title: "Fixture only", image: NSImage(), alternateImage: nil, handler: {})
    }

    func testTransferIsNotDeclaredFinishedAfterTwoSeconds() async throws {
        var begins = 0, finishes = 0, ends = 0
        let delegate = SharingLifecycleDelegate(id: UUID(), onEnd: { ends += 1 }, onBegin: { begins += 1 }, onFinish: { finishes += 1 })
        delegate.markServiceBegan()
        try await Task.sleep(for: .milliseconds(2200))
        XCTAssertEqual(begins, 1)
        XCTAssertEqual(finishes, 0)
        XCTAssertEqual(ends, 0)
        let fixture = service()
        delegate.sharingService(fixture, didShareItems: [])
        delegate.sharingService(fixture, didShareItems: [])
        XCTAssertEqual(finishes, 1)
        XCTAssertEqual(ends, 1)
    }

    func testPickerToServiceCountsOneSessionAndFailureEndsItOnce() {
        var begins = 0, finishes = 0, ends = 0
        let delegate = SharingLifecycleDelegate(id: UUID(), onEnd: { ends += 1 }, onBegin: { begins += 1 }, onFinish: { finishes += 1 })
        delegate.markPickerBegan()
        delegate.markServiceBegan()
        let fixture = service()
        delegate.sharingService(fixture, willShareItems: [])
        XCTAssertEqual(begins, 1)
        delegate.sharingService(fixture, didFailToShareItems: [], error: NSError(domain: "Fixture", code: 1))
        delegate.sharingService(fixture, didShareItems: [])
        delegate.markServiceBegan()
        XCTAssertEqual(begins, 1)
        XCTAssertEqual(finishes, 1)
        XCTAssertEqual(ends, 1)
    }

    func testPickerCancellationAndNoPresentationReleaseTheirOwnHold() {
        let board = SharingStateManager.shared
        let delegate = board.makeDelegate()
        delegate.markPickerBegan()
        XCTAssertTrue(board.preventNotchClose)
        delegate.sharingServicePicker(NSSharingServicePicker(items: []), didChoose: nil)
        XCTAssertFalse(board.preventNotchClose)
        let first = board.makeDelegate(), second = board.makeDelegate()
        first.markServiceBegan()
        second.cancelBeforePresentation()
        XCTAssertTrue(board.preventNotchClose)
        first.sharingService(service(), didShareItems: [])
        XCTAssertFalse(board.preventNotchClose)
    }

    func testHandOffFreesTheNotchWhileTheTransferKeepsRunning() {
        let board = SharingStateManager.shared
        var ends = 0
        let sending = board.makeDelegate { ends += 1 }
        sending.markServiceBegan()
        let other = board.makeDelegate()
        other.markPickerBegan()
        sending.handOff()
        sending.handOff()
        XCTAssertTrue(board.preventNotchClose, "the open picker still holds the notch")
        other.cancelBeforePresentation()
        XCTAssertFalse(board.preventNotchClose)
        XCTAssertEqual(ends, 0)
        sending.sharingService(service(), didShareItems: [])
        XCTAssertEqual(ends, 1)
        XCTAssertFalse(board.preventNotchClose)
    }
}
