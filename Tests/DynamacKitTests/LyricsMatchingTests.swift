import XCTest
@testable import DynamacKit

final class LyricsMatchingTests: XCTestCase {
    private func candidate(_ title: String, _ artist: String, _ duration: Double, lyrics: Bool = true) -> LyricsMatching.Candidate {
        .init(title: title, artist: artist, duration: duration, hasLyrics: lyrics)
    }

    func testSameSongSpelledDifferentlyStillMatches() {
        XCTAssertTrue(LyricsMatching.matches(candidate("Don't Go", "Reece Miller", 209), title: "Don\u{2019}t Go", artist: "Reece Miller", duration: 210))
        XCTAssertTrue(LyricsMatching.matches(candidate("Broken Wings", "Mr. Mister", 344), title: "Broken Wings - Remastered 2011", artist: "Mr Mister", duration: 345))
        XCTAssertTrue(LyricsMatching.matches(candidate("Song (feat. Guest)", "Main Artist", 200), title: "Song", artist: "Main Artist, Guest", duration: 200))
        XCTAssertTrue(LyricsMatching.matches(candidate("Don't Go", "Reece Miller", 213), title: "Don't Go", artist: "Reece Miller", duration: 209), "Spotify 3:29 versus LRCLIB 3:33")
        XCTAssertTrue(LyricsMatching.matches(candidate("Café", "Zoë", 180), title: "Cafe", artist: "Zoe", duration: 181))
    }

    func testRemasteredTitlesAndCreditVariantsStillFindTheSong() {
        XCTAssertEqual(LyricsMatching.searchTitle("Never Say No - 2023 Remaster"), "Never Say No")
        XCTAssertEqual(LyricsMatching.searchTitle("Song (feat. Guest) [Live]"), "Song")
        XCTAssertEqual(LyricsMatching.searchTitle("Heroes - Paris: the sequel"), "Heroes - Paris: the sequel", "a real subtitle without a version word stays")
        XCTAssertEqual(LyricsMatching.leadArtist("Drake & Future"), "Drake")
        XCTAssertTrue(LyricsMatching.matches(candidate("Never Say No", "Robby Hunter Band & Magic Hippies", 196), title: "Never Say No - 2023 Remaster",
                                             artist: "Magic City Hippies", duration: 192.6), "a credit with one word dropped is the same act")
        XCTAssertFalse(LyricsMatching.artistsAgree("Magic", "Magic City Hippies"), "one shared word never counts")
    }

    func testAnArtistNameContainingXIsNotSplit() {
        XCTAssertEqual(LyricsMatching.artistTokens("Alex"), ["alex"])
        XCTAssertEqual(LyricsMatching.artistTokens("Drake x Future"), ["drake", "future"])
    }

    func testDifferentSongsOrLengthsNeverMatch() {
        XCTAssertFalse(LyricsMatching.matches(candidate("Don't Go", "Reece Miller", 209), title: "Don't Go Away", artist: "Reece Miller", duration: 209))
        XCTAssertFalse(LyricsMatching.matches(candidate("Don't Go", "Someone Else", 209), title: "Don't Go", artist: "Reece Miller", duration: 209))
        XCTAssertFalse(LyricsMatching.matches(candidate("Don't Go", "Reece Miller", 260), title: "Don't Go", artist: "Reece Miller", duration: 209), "a different length is a different recording")
        XCTAssertFalse(LyricsMatching.matches(candidate("", "A", 100), title: "", artist: "A", duration: 100))
    }

    func testBestPrefersTheClosestLengthWithLyrics() {
        let list = [candidate("Song", "A", 205, lyrics: false), candidate("Song", "A", 203), candidate("Song", "A", 201), candidate("Other", "A", 200)]
        XCTAssertEqual(LyricsMatching.best(list, title: "Song", artist: "A", duration: 200)?.duration, 201)
        XCTAssertNil(LyricsMatching.best([candidate("Song", "A", 200, lyrics: false)], title: "Song", artist: "A", duration: 200))
    }
}
