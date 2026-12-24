import XCTest
@testable import MusicPlaybackKit

final class PlaybackStateTests: XCTestCase {
    private let anchor = Date(timeIntervalSince1970: 1_700_000_000)
    private var track: PlaybackState {
        PlaybackState(bundleIdentifier: "com.spotify.client", isPlaying: true,
                      title: "Channel 16", artist: "Kousto", album: "Album", currentTime: 10,
                      duration: 200, lastUpdated: anchor, artwork: Data([1, 2]), isFavorite: true)
    }
    private func update(_ json: String) throws -> NowPlayingUpdate {
        try JSONDecoder().decode(NowPlayingUpdate.self, from: Data(json.utf8))
    }

    func testPartialMetadataPreservesArtworkFavoriteAndClock() throws {
        let result = track.applying(try update(#"{"diff":true,"payload":{"volume":0.2}}"#), at: anchor.addingTimeInterval(5))
        XCTAssertEqual(result.artwork, track.artwork)
        XCTAssertTrue(result.isFavorite)
        XCTAssertEqual(result.lastUpdated, anchor)
        XCTAssertEqual(result.position(at: anchor.addingTimeInterval(5)), 15)
    }

    func testPauseFreezesEstimatedPositionAndResumeContinues() throws {
        let paused = track.applying(try update(#"{"diff":true,"payload":{"playing":false}}"#), at: anchor.addingTimeInterval(8))
        XCTAssertEqual(paused.currentTime, 18)
        XCTAssertEqual(paused.position(at: anchor.addingTimeInterval(30)), 18)
        let resumed = paused.applying(try update(#"{"diff":true,"payload":{"playing":true}}"#), at: anchor.addingTimeInterval(30))
        XCTAssertEqual(resumed.position(at: anchor.addingTimeInterval(35)), 23)
    }

    func testTimestampOnlyUpdateRebasesWithoutJumpingBackward() throws {
        let result = track.applying(try update(#"{"diff":true,"payload":{"timestamp":"2023-11-14T22:13:25.500Z"}}"#))
        XCTAssertEqual(result.lastUpdated.timeIntervalSince1970, 1_700_000_005.5, accuracy: 0.001)
        XCTAssertEqual(result.currentTime, 15.5, accuracy: 0.001)
        XCTAssertEqual(result.position(at: anchor.addingTimeInterval(8)), 18, accuracy: 0.001)
    }

    func testNewTrackCannotKeepPreviousArtworkDurationOrFavorite() throws {
        let result = track.applying(try update(#"{"diff":true,"payload":{"title":"New track"}}"#), at: anchor)
        XCTAssertNil(result.artwork)
        XCTAssertFalse(result.isFavorite)
        XCTAssertEqual(result.duration, 0)
        XCTAssertEqual(result.currentTime, 0)
    }

    func testSourceChangeClearsTrackAndFullEmptySnapshotClearsAll() throws {
        let changed = track.applying(try update(#"{"diff":true,"payload":{"bundleIdentifier":"com.apple.Music"}}"#))
        XCTAssertEqual(changed.title, "")
        XCTAssertNil(changed.artwork)
        let empty = track.applying(try update(#"{"payload":{}}"#))
        XCTAssertFalse(empty.isPlaying)
        XCTAssertEqual(empty.title, "")
        XCTAssertEqual(empty.bundleIdentifier, "")
        XCTAssertNil(empty.artwork)
    }

    func testDelayedArtworkPreservesCurrentClockAndRejectsOtherTrack() {
        var latest = track
        latest.currentTime = 90
        latest.isPlaying = false
        latest.volume = 0.8
        let merged = latest.mergingArtwork(Data([3]), requestedFor: track)
        XCTAssertEqual(merged?.currentTime, 90)
        XCTAssertEqual(merged?.isPlaying, false)
        XCTAssertEqual(merged?.volume, 0.8)
        latest.title = "Another track"
        XCTAssertNil(latest.mergingArtwork(Data([3]), requestedFor: track))
    }

    func testClockIsBoundedAndRejectsInvalidNumbers() {
        XCTAssertEqual(track.position(at: anchor.addingTimeInterval(1_000)), 200)
        XCTAssertEqual(track.position(at: anchor.addingTimeInterval(-100)), 10)
        var invalid = track
        invalid.currentTime = .nan
        invalid.playbackRate = .infinity
        XCTAssertEqual(invalid.position(at: anchor.addingTimeInterval(10)), 0)
        invalid.duration = .infinity
        XCTAssertEqual(invalid.position(at: anchor), 0)
        invalid = track
        invalid.lastUpdated = .distantPast
        XCTAssertEqual(invalid.position(at: anchor), 10)
    }

    func testExplicitPositionAndTimingSurviveDurationArrivingLater() throws {
        let newTrack = track.applying(try update(#"{"diff":true,"payload":{"title":"Next","elapsedTime":30}}"#), at: anchor)
        let timed = newTrack.applying(try update(#"{"diff":true,"payload":{"duration":180}}"#), at: anchor)
        XCTAssertEqual(timed.currentTime, 30)
        XCTAssertEqual(timed.position(at: anchor), 30)
    }

    func testFractionlessTimestampAndSpeedChange() throws {
        let result = track.applying(try update(#"{"diff":true,"payload":{"timestamp":"2023-11-14T22:13:25Z","playbackRate":2}}"#))
        XCTAssertEqual(result.currentTime, 15)
        XCTAssertEqual(result.position(at: anchor.addingTimeInterval(7)), 19)
    }

    func testEqualityIncludesAnchorSpeedAndVolume() {
        var modified = track
        modified.volume = 0.2
        XCTAssertNotEqual(modified, track)
        modified = track; modified.lastUpdated = anchor.addingTimeInterval(1)
        XCTAssertNotEqual(modified, track)
        modified = track; modified.playbackRate = 2
        XCTAssertNotEqual(modified, track)
    }
}
