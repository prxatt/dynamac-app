import Foundation
import XCTest
@testable import ShelfStorageKit

final class ShelfFileInboxTests: XCTestCase {
    private var fixture: URL!
    private var inbox: URL { fixture.appendingPathComponent("ShelfInbox") }

    override func setUpWithError() throws {
        fixture = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: fixture, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: fixture)
    }

    func testImportSurvivesSourceRemovalAndKeepsSameNamedFilesSeparate() throws {
        let source = fixture.appendingPathComponent("cut.mov")
        try Data("first cut".utf8).write(to: source)
        let first = try XCTUnwrap(ShelfFileInbox.importFile(from: source, into: inbox))
        try Data("revised cut".utf8).write(to: source)
        let second = try XCTUnwrap(ShelfFileInbox.importFile(from: source, into: inbox))
        try FileManager.default.removeItem(at: source)
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(try Data(contentsOf: first), Data("first cut".utf8))
        XCTAssertEqual(try Data(contentsOf: second), Data("revised cut".utf8))
    }

    func testSimilarFolderNameIsCopiedInsteadOfMistakenForOwnedFile() throws {
        let sibling = fixture.appendingPathComponent("ShelfInbox-backup")
        try FileManager.default.createDirectory(at: sibling, withIntermediateDirectories: true)
        let source = sibling.appendingPathComponent("notes.txt")
        try Data("keep me".utf8).write(to: source)
        let copy = try XCTUnwrap(ShelfFileInbox.importFile(from: source, into: inbox))
        XCTAssertNotEqual(copy, source)
        XCTAssertTrue(copy.path.hasPrefix(inbox.path + "/"))
        XCTAssertEqual(try Data(contentsOf: source), try Data(contentsOf: copy))
    }

    func testSymbolicLinkOutsideInboxGetsDurableCopy() throws {
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        let source = fixture.appendingPathComponent("outside.txt")
        try Data("original".utf8).write(to: source)
        let link = inbox.appendingPathComponent("external-link.txt")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: source)
        let copy = try XCTUnwrap(ShelfFileInbox.importFile(from: link, into: inbox))
        // Foundation copies a symlink as a symlink; an owned copy must follow it.
        try FileManager.default.removeItem(at: source)
        XCTAssertEqual(try Data(contentsOf: copy), Data("original".utf8))
    }

    func testOwnedFilesAreReusedAndFoldersKeepTheirContents() throws {
        let directory = fixture.appendingPathComponent("Project")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("treatment".utf8).write(to: directory.appendingPathComponent("draft.txt"))
        let copy = try XCTUnwrap(ShelfFileInbox.importFile(from: directory, into: inbox))
        XCTAssertEqual(ShelfFileInbox.importFile(from: copy, into: inbox), copy)
        XCTAssertEqual(try Data(contentsOf: copy.appendingPathComponent("draft.txt")), Data("treatment".utf8))
        XCTAssertNil(ShelfFileInbox.importFile(from: fixture.appendingPathComponent("missing"), into: inbox))
    }

    func testProviderDataNeverDeletesTheBorrowedFileOrParent() throws {
        let provider = fixture.appendingPathComponent("com.apple.SwiftUI.filePromises")
        try FileManager.default.createDirectory(at: provider, withIntermediateDirectories: true)
        let source = provider.appendingPathComponent("cut.mov")
        let bytes = Data("borrowed source".utf8)
        try bytes.write(to: source)
        XCTAssertEqual(ShelfFileInbox.readProviderData(from: source), bytes)
        XCTAssertEqual(try Data(contentsOf: source), bytes)
        XCTAssertTrue(FileManager.default.fileExists(atPath: provider.path))
        let ordinary = fixture.appendingPathComponent("ordinary.txt")
        try bytes.write(to: ordinary)
        XCTAssertEqual(ShelfFileInbox.readProviderData(from: ordinary), bytes)
        XCTAssertNil(ShelfFileInbox.readProviderData(from: URL(string: "https://example.com/file")!))
    }

    func testTemporaryFileNamesCannotEscapeTheirGeneratedDirectory() throws {
        let root = fixture.appendingPathComponent("owned-temporary")
        for suggested: String? in ["../../escape.txt", "/absolute.txt", "..", ".", "", nil, "bad\0name"] {
            let url = try XCTUnwrap(ShelfTemporaryFiles.create(data: Data("generated".utf8), suggestedName: suggested, into: root))
            XCTAssertEqual(url.deletingLastPathComponent().deletingLastPathComponent().pathComponents, root.pathComponents)
            XCTAssertEqual(try Data(contentsOf: url), Data("generated".utf8))
            XCTAssertTrue(ShelfTemporaryFiles.removeOwnedFile(at: url, from: root))
            XCTAssertFalse(FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path))
            XCTAssertTrue(FileManager.default.fileExists(atPath: root.path))
        }
    }

    func testCleanupRefusesForeignFilesSimilarFoldersAndSymlinks() throws {
        let root = fixture.appendingPathComponent("owned-temporary")
        let source = fixture.appendingPathComponent("foreign.txt")
        try Data("keep".utf8).write(to: source)
        XCTAssertFalse(ShelfTemporaryFiles.removeOwnedFile(at: source, from: root))
        let sibling = fixture.appendingPathComponent("owned-temporary-backup/session")
        try FileManager.default.createDirectory(at: sibling, withIntermediateDirectories: true)
        let siblingFile = sibling.appendingPathComponent("foreign.txt")
        try Data("backup".utf8).write(to: siblingFile)
        XCTAssertFalse(ShelfTemporaryFiles.removeOwnedFile(at: siblingFile, from: root))
        let owned = try XCTUnwrap(ShelfTemporaryFiles.create(data: Data("ours".utf8), suggestedName: "owned.txt", into: root))
        let link = owned.deletingLastPathComponent().appendingPathComponent("foreign-link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: source)
        XCTAssertFalse(ShelfTemporaryFiles.removeOwnedFile(at: link, from: root))
        XCTAssertTrue(ShelfTemporaryFiles.removeOwnedFile(at: owned, from: root))
        // Cleanup keeps a directory containing another item and never removes its target.
        XCTAssertTrue(FileManager.default.fileExists(atPath: link.path))
        XCTAssertEqual(try Data(contentsOf: source), Data("keep".utf8))
        XCTAssertEqual(try Data(contentsOf: siblingFile), Data("backup".utf8))
    }

    func testFallbackCopySurvivesCleanupOfOnlyItsOwnedScratchFile() throws {
        let root = fixture.appendingPathComponent("owned-temporary")
        let scratch = try XCTUnwrap(ShelfTemporaryFiles.create(data: Data("drop".utf8), suggestedName: "cut.mov", into: root))
        let owned = try XCTUnwrap(ShelfFileInbox.importFile(from: scratch, into: inbox))
        XCTAssertTrue(ShelfTemporaryFiles.removeOwnedFile(at: scratch, from: root))
        XCTAssertEqual(try Data(contentsOf: owned), Data("drop".utf8))
    }

    func testRefusesAnItemLargerThanTheLimitAndSaysWhy() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("inbox-\(UUID().uuidString)")
        let source = FileManager.default.temporaryDirectory.appendingPathComponent("big-\(UUID().uuidString).bin")
        defer { try? FileManager.default.removeItem(at: root); try? FileManager.default.removeItem(at: source) }
        try Data(repeating: 1, count: 2048).write(to: source)
        var message: String?
        let token = NotificationCenter.default.addObserver(forName: .shelfImportRefused, object: nil, queue: nil) { message = $0.userInfo?["message"] as? String }
        defer { NotificationCenter.default.removeObserver(token) }
        XCTAssertNil(ShelfFileInbox.importFile(from: source, into: root, maxBytes: 1024))
        XCTAssertNotNil(message)
        XCTAssertNotNil(ShelfFileInbox.importFile(from: source, into: root, maxBytes: 4096))
    }

    func testFolderSizeCountsEverythingInside() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("folder-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("a"), withIntermediateDirectories: true)
        try Data(repeating: 1, count: 100).write(to: folder.appendingPathComponent("a/one"))
        try Data(repeating: 1, count: 50).write(to: folder.appendingPathComponent("two"))
        XCTAssertEqual(ShelfFileInbox.size(of: folder, stopAfter: 10_000), 150)
    }
}
