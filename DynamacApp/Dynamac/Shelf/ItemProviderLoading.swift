import Foundation
import UniformTypeIdentifiers

/// Async helpers that turn whatever a drag hands us into plain values.
/// Provider-owned temporary files vanish when a load callback returns, so anything that must
/// survive is copied into the inbox inside the callback.
extension NSItemProvider {

    // MARK: Files

    /// A durable local copy of the dragged file, or nil when the provider carries no file
    /// (web links yield nil as well).
    func convertToOwnedFileURL() async -> URL? {
        // 1. A URL object. File URLs are copied; a web URL means this is not a file at all.
        if let url = await loadURLObject() {
            return url.isFileURL ? Self.ownedCopy(of: url) : nil
        }
        // 2. The raw file-url item (what Finder registers).
        if let url = await loadFileURL(typeIdentifier: UTType.fileURL.identifier) {
            return Self.ownedCopy(of: url)
        }
        // 3. A file representation, copied before the system removes it.
        if hasItemConformingToTypeIdentifier(UTType.fileURL.identifier),
           let copy = await copyFileRepresentation(typeIdentifier: UTType.fileURL.identifier, inPlace: false) {
            return copy
        }
        // 4. Generic data, only when the provider is not just text or a link.
        let isTextual = hasItemConformingToTypeIdentifier(UTType.plainText.identifier)
            || hasItemConformingToTypeIdentifier(UTType.utf8PlainText.identifier)
            || hasItemConformingToTypeIdentifier(UTType.url.identifier)
        if !isTextual, hasItemConformingToTypeIdentifier(UTType.data.identifier) {
            if let copy = await copyFileRepresentation(typeIdentifier: UTType.data.identifier, inPlace: true) {
                return copy
            }
            if let url = await loadFileURL(typeIdentifier: UTType.data.identifier) {
                return Self.ownedCopy(of: url)
            }
        }
        return nil
    }

    private static func ownedCopy(of url: URL) -> URL? {
        guard url.isFileURL else { return nil }
        return url.accessSecurityScopedResource { ShelfFileInbox.importFile(from: $0) }
    }

    private func copyFileRepresentation(typeIdentifier: String, inPlace: Bool) async -> URL? {
        await withCheckedContinuation { continuation in
            if inPlace {
                _ = loadInPlaceFileRepresentation(forTypeIdentifier: typeIdentifier) { url, _, _ in
                    guard let url else { return continuation.resume(returning: nil) }
                    continuation.resume(returning: url.accessSecurityScopedResource {
                        ShelfFileInbox.importFile(from: $0)
                    })
                }
            } else {
                _ = loadFileRepresentation(forTypeIdentifier: typeIdentifier) { url, _ in
                    guard let url else { return continuation.resume(returning: nil) }
                    continuation.resume(returning: ShelfFileInbox.importFile(from: url))
                }
            }
        }
    }

    // MARK: URLs

    /// Any URL the provider can produce (file or web), unfiltered.
    func extractItem() async -> URL? {
        if let url = await loadURLObject() { return url }
        if let url = await loadFileURL(typeIdentifier: UTType.fileURL.identifier) { return url }
        return await loadURL(typeIdentifier: UTType.url.identifier)
    }

    func extractFileURL() async -> URL? {
        if let url = await loadURLObject(), url.isFileURL { return url }
        return await loadFileURL(typeIdentifier: UTType.fileURL.identifier)
    }

    /// A URL that carries a scheme; bare strings and paths are rejected.
    func extractURL() async -> URL? {
        if let url = await loadURL(typeIdentifier: UTType.url.identifier) { return url }
        if let url = await loadURLObject(), url.scheme != nil { return url }
        return nil
    }

    func loadFileURL(typeIdentifier: String) async -> URL? {
        guard hasItemConformingToTypeIdentifier(typeIdentifier),
              let item = await loadRawItem(typeIdentifier: typeIdentifier),
              let url = Self.coerceToURL(item), url.isFileURL
        else { return nil }
        return url
    }

    func loadURL(typeIdentifier: String) async -> URL? {
        guard hasItemConformingToTypeIdentifier(typeIdentifier),
              let item = await loadRawItem(typeIdentifier: typeIdentifier),
              let url = Self.coerceToURL(item), url.scheme != nil
        else { return nil }
        return url
    }

    private func loadURLObject() async -> URL? {
        guard canLoadObject(ofClass: URL.self) else { return nil }
        return await withCheckedContinuation { (continuation: CheckedContinuation<URL?, Never>) in
            _ = loadObject(ofClass: URL.self) { url, _ in continuation.resume(returning: url) }
        }
    }

    // MARK: Text and data

    func extractText() async -> String? {
        if let text = await loadText(typeIdentifier: UTType.utf8PlainText.identifier) { return text }
        return await loadText(typeIdentifier: UTType.plainText.identifier)
    }

    func loadText(typeIdentifier: String) async -> String? {
        guard hasItemConformingToTypeIdentifier(typeIdentifier),
              let item = await loadRawItem(typeIdentifier: typeIdentifier)
        else { return nil }
        switch item {
        case let string as String: return string
        case let data as Data: return String(data: data, encoding: .utf8)
        case let url as URL: return url.absoluteString
        default: return nil
        }
    }

    /// Raw bytes of the dragged content. When the bytes come from a file URL and the provider has no
    /// suggested name yet, the file's name becomes the suggestion.
    func loadData() async -> Data? {
        if let data: Data = await withCheckedContinuation({ continuation in
            _ = loadDataRepresentation(forTypeIdentifier: UTType.data.identifier) { data, _ in
                continuation.resume(returning: data)
            }
        }) {
            return data
        }
        if let url = await extractFileURL() {
            if suggestedName == nil { suggestedName = url.lastPathComponent }
            return url.accessSecurityScopedResource { ShelfFileInbox.readProviderData(from: $0) }
        }
        return nil
    }

    // MARK: Coercion

    private func loadRawItem(typeIdentifier: String) async -> NSSecureCoding? {
        await withCheckedContinuation { continuation in
            loadItem(forTypeIdentifier: typeIdentifier, options: nil) { item, _ in
                continuation.resume(returning: item)
            }
        }
    }

    /// A loaded item can be a URL, UTF-8 URL bytes, bookmark bytes, a URL string or a bare path.
    static func coerceToURL(_ item: NSSecureCoding) -> URL? {
        switch item {
        case let url as URL:
            return url
        case let data as Data:
            if let string = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !string.isEmpty, let url = url(fromString: string) {
                return url
            }
            var stale = false
            return try? URL(resolvingBookmarkData: data, options: [.withoutUI],
                            relativeTo: nil, bookmarkDataIsStale: &stale)
        case let string as String:
            return url(fromString: string.trimmingCharacters(in: .whitespacesAndNewlines))
        default:
            return nil
        }
    }

    private static func url(fromString string: String) -> URL? {
        if string.hasPrefix("/") { return URL(fileURLWithPath: string) }
        guard let url = URL(string: string), url.scheme != nil else { return nil }
        return url
    }
}
