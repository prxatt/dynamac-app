import Foundation

/// Creates and resolves the bookmark blobs stored for file items.
enum ShelfBookmark {
    enum BookmarkError: Error {
        case notAFileURL
        case missingFile
    }

    struct Resolution {
        let url: URL
        /// Present when the system reported the bookmark as stale; store it in place of the old one.
        let refreshedBookmark: Data?
    }

    static func make(for url: URL) throws -> Data {
        guard url.isFileURL else { throw BookmarkError.notAFileURL }
        guard FileManager.default.fileExists(atPath: url.path) else { throw BookmarkError.missingFile }
        if let scoped = try? url.bookmarkData(options: .withSecurityScope) {
            return scoped
        }
        return try url.bookmarkData(options: .minimalBookmark)
    }

    static func resolve(_ data: Data) -> Resolution? {
        guard !data.isEmpty else { return nil }
        let attempts: [URL.BookmarkResolutionOptions] = [
            [.withSecurityScope, .withoutUI],
            [.withoutUI],
        ]
        for options in attempts {
            var stale = false
            guard let url = try? URL(
                resolvingBookmarkData: data, options: options,
                relativeTo: nil, bookmarkDataIsStale: &stale)
            else { continue }
            var refreshed: Data?
            if stale {
                let creation: URL.BookmarkCreationOptions =
                    options.contains(.withSecurityScope) ? .withSecurityScope : .minimalBookmark
                refreshed = try? url.bookmarkData(options: creation)
            }
            return Resolution(url: url, refreshedBookmark: refreshed)
        }
        return nil
    }
}
