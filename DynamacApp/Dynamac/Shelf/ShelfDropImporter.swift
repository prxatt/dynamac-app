import Foundation
import OSLog

/// Turns dropped providers (or chosen file URLs) into shelf items.
enum ShelfDropImporter {
    private static let log = Logger(subsystem: "com.dynamac.app", category: "ShelfImport")

    /// Providers are handled one after another so result order matches drop order.
    static func items(from providers: [NSItemProvider]) async -> [ShelfItem] {
        var result: [ShelfItem] = []
        for provider in providers {
            if let item = await item(from: provider) { result.append(item) }
        }
        return result
    }

    static func items(fromFileURLs urls: [URL]) async -> [ShelfItem] {
        await Task.detached(priority: .userInitiated) {
            urls.compactMap { url -> ShelfItem? in
                guard let owned = url.accessSecurityScopedResource(accessor: { ShelfFileInbox.importFile(from: $0) }) else {
                    log.error("Could not import \(url.lastPathComponent, privacy: .public)")
                    return nil
                }
                return fileItem(for: owned)
            }
        }.value
    }

    /// First match wins: file, link, text, raw data.
    static func item(from provider: NSItemProvider) async -> ShelfItem? {
        if let owned = await provider.convertToOwnedFileURL() {
            return fileItem(for: owned)
        }
        if let url = await provider.extractURL(), !url.isFileURL {
            return ShelfItem(kind: .link(url))
        }
        if let text = await provider.extractText() {
            return ShelfItem(kind: .text(text))
        }
        if let data = await provider.loadData() {
            return await importRawData(data, suggestedName: provider.suggestedName)
        }
        return nil
    }

    private static func importRawData(_ data: Data, suggestedName: String?) async -> ShelfItem? {
        await Task.detached(priority: .userInitiated) {
            do {
                let temp = try ShelfTemporaryFiles.write(data, named: suggestedName ?? "Dropped Data")
                defer { ShelfTemporaryFiles.remove(temp) }
                guard let owned = ShelfFileInbox.importFile(from: temp) else { return nil }
                return fileItem(for: owned)
            } catch {
                log.error("Raw data import failed: \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }.value
    }

    private static func fileItem(for url: URL) -> ShelfItem? {
        do {
            return ShelfItem(kind: .file(bookmark: try ShelfBookmark.make(for: url)))
        } catch {
            log.error("Bookmark failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
