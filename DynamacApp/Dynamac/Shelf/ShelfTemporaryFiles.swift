import Foundation

/// Scratch area for files the Shelf generates (text, links, zips, converted images, PDFs).
/// Removal is deliberately narrow: only `<root>/<unique folder>/<file>` can ever be deleted.
enum ShelfTemporaryFiles {
    static let folderName = "Dynamac-ShelfTemporary"
    static let fallbackName = "Untitled.dat"

    static var root: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(folderName, isDirectory: true)
    }

    /// Keeps only the last path component and rejects anything unusable as a file name.
    static func sanitizedName(_ proposed: String) -> String {
        let last = (proposed as NSString).lastPathComponent
        if last.isEmpty || last == "." || last == ".." || last == "/" { return fallbackName }
        if last.utf8.contains(0) || last.utf8.count > 255 { return fallbackName }
        return last
    }

    /// Reserves a fresh unique folder and returns the (not yet existing) file URL inside it.
    static func reserveFileURL(named name: String, in root: URL = ShelfTemporaryFiles.root) throws -> URL {
        let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(sanitizedName(name), isDirectory: false)
    }

    /// Writes `data` to `<root>/<UUID>/<sanitised name>`; nil when it cannot be written.
    static func create(data: Data, suggestedName: String?, into root: URL = ShelfTemporaryFiles.root) -> URL? {
        guard let url = try? reserveFileURL(named: suggestedName ?? fallbackName, in: root) else { return nil }
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
            return nil
        }
    }

    static func write(_ data: Data, named name: String) throws -> URL {
        let url = try reserveFileURL(named: name)
        try data.write(to: url, options: .atomic)
        return url
    }

    /// Deletes a generated file. Returns false (and does nothing) for anything outside the guarded depth.
    @discardableResult
    static func remove(_ url: URL) -> Bool {
        removeOwnedFile(at: url, from: root)
    }

    @discardableResult
    static func removeOwnedFile(at url: URL, from root: URL) -> Bool {
        guard url.isFileURL else { return false }
        let rootParts = root.resolvingSymlinksInPath().standardizedFileURL.pathComponents
        let target = url.standardizedFileURL.resolvingSymlinksInPath()
        let parts = target.pathComponents
        guard parts.count == rootParts.count + 2, Array(parts.prefix(rootParts.count)) == rootParts else {
            return false
        }
        let fm = FileManager.default
        let folder = target.deletingLastPathComponent()
        var removed = false
        do {
            try fm.removeItem(at: target)
            removed = true
        } catch {
            removed = !fm.fileExists(atPath: target.path)
        }
        if let rest = try? fm.contentsOfDirectory(atPath: folder.path), rest.isEmpty {
            try? fm.removeItem(at: folder)
        }
        return removed
    }
}
