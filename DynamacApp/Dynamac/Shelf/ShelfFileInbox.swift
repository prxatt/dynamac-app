import Foundation

/// Durable, app-owned copies of everything dropped on the Shelf, so items outlive the drag
/// session and any sandbox extension the source file came with.
extension Notification.Name {
    /// Posted when the Shelf declines a file; userInfo["message"] is a sentence for the person.
    static let shelfImportRefused = Notification.Name("com.dynamac.shelf.importRefused")
}

enum ShelfFileInbox {
    /// The Shelf keeps its own copy of everything dropped on it, so one item may not be larger than this.
    static let maxItemBytes: Int64 = 2 * 1_073_741_824
    /// Free space that must remain after a copy.
    static let reservedFreeBytes: Int64 = 2 * 1_073_741_824

    static var root: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base
            .appendingPathComponent("Dynamac", isDirectory: true)
            .appendingPathComponent("ShelfInbox", isDirectory: true)
    }

    /// Copies `url` into `<root>/<UUID>/<name>` and returns the copy. Files already in the inbox are
    /// returned as is. Returns nil when the source is missing or the copy fails (nothing is left behind).
    static func importFile(from url: URL, into root: URL = ShelfFileInbox.root, maxBytes: Int64 = ShelfFileInbox.maxItemBytes) -> URL? {
        let fm = FileManager.default
        guard url.isFileURL, fm.fileExists(atPath: url.path) else { return nil }

        if contains(url, in: root) { return url }

        let source = url.resolvingSymlinksInPath()
        guard fm.fileExists(atPath: source.path) else { return nil }
        // Refuse, with a reason, what would fill the disk or freeze the drop for minutes.
        let bytes = size(of: source, stopAfter: maxBytes)
        let free = (try? source.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage ?? Int64.max
        if bytes > maxBytes || bytes > free - reservedFreeBytes {
            let sizeText = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
            let reason = bytes > maxBytes
                ? "The Shelf keeps a copy of each item and holds up to \(ByteCountFormatter.string(fromByteCount: maxBytes, countStyle: .file))."
                : "There is not enough free disk space for a copy."
            NotificationCenter.default.post(name: .shelfImportRefused, object: nil, userInfo: [
                "message": "\(url.lastPathComponent) is \(sizeText). \(reason)"])
            return nil
        }
        let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let name = ShelfTemporaryFiles.sanitizedName(url.lastPathComponent)
        let destination = folder.appendingPathComponent(name)
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try fm.copyItem(at: source, to: destination)
            return destination
        } catch {
            try? fm.removeItem(at: folder)
            return nil
        }
    }

    /// Size of a file or the folder tree under it, counting stops once it passes `stopAfter`.
    static func size(of url: URL, stopAfter limit: Int64) -> Int64 {
        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDirectory) else { return 0 }
        guard isDirectory.boolValue else {
            return Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        }
        var total: Int64 = 0
        let keys: [URLResourceKey] = [.fileSizeKey, .isRegularFileKey]
        guard let walker = fm.enumerator(at: url, includingPropertiesForKeys: keys) else { return 0 }
        for case let file as URL in walker {
            let values = try? file.resourceValues(forKeys: Set(keys))
            if values?.isRegularFile == true { total += Int64(values?.fileSize ?? 0) }
            if total > limit { return total }
        }
        return total
    }

    /// Bytes of a file a provider handed over (nil if unreadable).
    static func readProviderData(from url: URL) -> Data? {
        try? Data(contentsOf: url, options: .mappedIfSafe)
    }

    static func contains(_ url: URL, in root: URL = ShelfFileInbox.root) -> Bool {
        let rootParts = root.resolvingSymlinksInPath().standardizedFileURL.pathComponents
        let parts = url.resolvingSymlinksInPath().standardizedFileURL.pathComponents
        return parts.count > rootParts.count && Array(parts.prefix(rootParts.count)) == rootParts
    }
}
