import Foundation
import XCTest
@testable import ShelfStorageKit

final class ShelfArchiveTests: XCTestCase {
    private var fixture: URL!
    private var sources: URL { fixture.appendingPathComponent("sources") }
    private var output: URL { fixture.appendingPathComponent("archives") }

    override func setUpWithError() throws {
        fixture = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: fixture) }

    private func write(_ name: String, contents: String) throws -> URL {
        let url = sources.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contents.utf8).write(to: url)
        return url
    }
    private func extract(_ archive: URL) throws -> URL {
        let dest = fixture.appendingPathComponent(UUID().uuidString)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        p.arguments = ["-q", archive.path, "-d", dest.path]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run(); p.waitUntilExit()
        XCTAssertEqual(p.terminationStatus, 0)
        return dest
    }
    private func text(_ name: String, in folder: URL) throws -> String {
        try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
    }

    func testLiteralSingleFileNamesAndOriginalsArePreserved() throws {
        for name in ["-cut.txt", "cut[1]*?.txt", "編集 notes.txt"] {
            let source = try write(name, contents: "literal \(name)")
            let archive = try ShelfArchive.create(from: [source], into: output)
            let extracted = try extract(archive)
            XCTAssertEqual(try text(name, in: extracted), "literal \(name)")
            XCTAssertEqual(try String(contentsOf: source, encoding: .utf8), "literal \(name)")
            XCTAssertTrue(ShelfTemporaryFiles.removeOwnedFile(at: archive, from: output))
        }
    }

    func testFolderAndHiddenFilesKeepTheirStructure() throws {
        _ = try write("Project/.hidden", contents: "hidden")
        _ = try write("Project/cuts/draft.txt", contents: "draft")
        let archive = try ShelfArchive.create(from: [sources.appendingPathComponent("Project")], into: output)
        let extracted = try extract(archive)
        XCTAssertEqual(try text("Project/.hidden", in: extracted), "hidden")
        XCTAssertEqual(try text("Project/cuts/draft.txt", in: extracted), "draft")
    }

    func testDuplicateNamesAndArchiveNameCollisionKeepEveryFile() throws {
        let first = try write("one/cut.txt", contents: "first")
        let second = try write("two/cut.txt", contents: "second")
        let existingArchive = try write("Archive.zip", contents: "an input with the output's name")
        let archive = try ShelfArchive.create(from: [first, second, existingArchive], into: output)
        let extracted = try extract(archive)
        XCTAssertEqual(try text("cut.txt", in: extracted), "first")
        XCTAssertEqual(try text("cut (2).txt", in: extracted), "second")
        XCTAssertEqual(try text("Archive.zip", in: extracted), "an input with the output's name")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: archive.deletingLastPathComponent().path), ["Archive.zip"])
    }

    func testMissingSelectionDoesNotProducePartialArchive() throws {
        let valid = try write("keep.txt", contents: "keep")
        XCTAssertThrowsError(try ShelfArchive.create(from: [valid, sources.appendingPathComponent("missing.txt")], into: output))
        XCTAssertThrowsError(try ShelfArchive.create(from: [], into: output))
        XCTAssertThrowsError(try ShelfArchive.create(from: [URL(string: "https://example.com/file")!], into: output))
        XCTAssertFalse(FileManager.default.fileExists(atPath: output.path))
        XCTAssertEqual(try String(contentsOf: valid, encoding: .utf8), "keep")
    }

    func testCustomNameStaysInOwnedFolderAndGetsZipExtension() throws {
        let source = try write("keep.txt", contents: "keep")
        let archive = try ShelfArchive.create(from: [source], suggestedName: "../../Delivery", into: output)
        XCTAssertEqual(archive.lastPathComponent, "Delivery.zip")
        XCTAssertEqual(archive.deletingLastPathComponent().deletingLastPathComponent().pathComponents, output.pathComponents)
        XCTAssertEqual(try text("keep.txt", in: extract(archive)), "keep")
    }

    func testRecursiveOutputSelectionIsRejected() throws {
        XCTAssertThrowsError(try ShelfArchive.create(from: [fixture], into: output))
        XCTAssertFalse(FileManager.default.fileExists(atPath: output.path))
    }
}
