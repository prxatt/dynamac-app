import AppKit

/// What a cell shows for an item: name, kind caption and (for files) the resolved location.
struct ShelfItemPresentation: Equatable {
    var name: String
    var caption: String
    var fileURL: URL?

    static func make(for item: ShelfItem, fileURL: URL?) -> ShelfItemPresentation {
        switch item.kind {
        case .file:
            let ext = fileURL?.pathExtension ?? ""
            return ShelfItemPresentation(
                name: fileURL.map(fileDisplayName(for:)) ?? "",
                caption: ext.isEmpty ? "File" : ext.uppercased(),
                fileURL: fileURL)
        case .text(let string):
            return ShelfItemPresentation(
                name: string.trimmingCharacters(in: .whitespacesAndNewlines), caption: "Text", fileURL: nil)
        case .link(let url):
            var name = url.absoluteString
            for prefix in ["https://", "http://"] where name.hasPrefix(prefix) {
                name.removeFirst(prefix.count)
                break
            }
            return ShelfItemPresentation(name: name, caption: "Link", fileURL: nil)
        }
    }

    /// Finder's localized name, except for the app's own stored text blocks and web locations.
    static func fileDisplayName(for url: URL) -> String {
        let folders = url.deletingLastPathComponent().pathComponents
        if url.pathExtension.lowercased() == "json", folders.contains("TextBlocks"),
           let title = textBlockTitle(at: url) {
            return title
        }
        if url.pathExtension.lowercased() == "webloc", folders.contains("WebLocs"),
           let title = weblocTitle(at: url) {
            return title
        }
        return FileManager.default.displayName(atPath: url.path)
    }

    private static func textBlockTitle(at url: URL) -> String? {
        guard let data = url.accessSecurityScopedResource(accessor: { try? Data(contentsOf: $0) }),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        var candidate = (json["title"] as? String) ?? ""
        if candidate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let body = (json["text"] as? String) ?? (json["content"] as? String) ?? (json["body"] as? String) ?? ""
            candidate = body.split(whereSeparator: { $0.isNewline }).first.map { String($0) } ?? ""
        }
        candidate = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !candidate.isEmpty else { return nil }
        return candidate.count > 50 ? String(candidate.prefix(50)) + "\u{2026}" : candidate
    }

    private static func weblocTitle(at url: URL) -> String? {
        guard let data = url.accessSecurityScopedResource(accessor: { try? Data(contentsOf: $0) }),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        if let title = plist["Title"] as? String, !title.isEmpty { return title }
        return plist["URL"] as? String
    }
}
