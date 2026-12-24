import XCTest
@testable import DynamacKit

final class NowPlayingEmptyStateTests: XCTestCase {
    func testNamesTheOpenPlayerAndNeverInventsATrack() {
        XCTAssertEqual(NowPlayingEmptyState.make(openPlayers: [.spotify], last: nil),
                       .init(title: "Spotify is ready", detail: "Press play in Spotify", isMemory: false))
        XCTAssertEqual(NowPlayingEmptyState.make(openPlayers: [.appleMusic], last: nil).title, "Music is ready")
        XCTAssertEqual(NowPlayingEmptyState.make(openPlayers: [], last: nil),
                       .init(title: "Play something", detail: "Open Spotify or Music", isMemory: false))
    }

    func testLastPlayedLeadsAndIsMarkedAsMemory() {
        let last = LastPlayedTrack(title: "Morning light", artist: "Demo Artist")
        let open = NowPlayingEmptyState.make(openPlayers: [.spotify], last: last)
        XCTAssertEqual(open.title, "Morning light")
        XCTAssertEqual(open.detail, "Last played · Demo Artist")
        XCTAssertTrue(open.isMemory)
        XCTAssertEqual(NowPlayingEmptyState.make(openPlayers: [], last: .init(title: "X", artist: "")).detail, "Last played")
    }

    func testStoreKeepsOnlyRealTracks() {
        let defaults = UserDefaults(suiteName: "now-playing-test-\(UUID().uuidString)")!
        XCTAssertNil(LastPlayedStore.load(defaults: defaults))
        LastPlayedStore.save(title: "  ", artist: "A", defaults: defaults)
        XCTAssertNil(LastPlayedStore.load(defaults: defaults))
        LastPlayedStore.save(title: " Song ", artist: " Band ", defaults: defaults)
        XCTAssertEqual(LastPlayedStore.load(defaults: defaults), LastPlayedTrack(title: "Song", artist: "Band"))
        LastPlayedStore.save(title: String(repeating: "x", count: 500), artist: "", defaults: defaults)
        XCTAssertEqual(LastPlayedStore.load(defaults: defaults)?.title, "Song")
    }
}
