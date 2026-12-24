import AppKit
import QuickLook
import QuickLookThumbnailing

/// Quick Look thumbnails keyed by path and size. Concurrent requests for the same key share one
/// task; failures are never cached.
@MainActor
final class ShelfThumbnailStore {
    static let shared = ShelfThumbnailStore()

    private struct Key: Hashable {
        let path: String
        let width: Int
        let height: Int
    }

    private var cache: [Key: NSImage] = [:]
    private var inFlight: [Key: Task<NSImage?, Never>] = [:]

    func thumbnail(for url: URL, size: CGSize = CGSize(width: 56, height: 56)) async -> NSImage? {
        let key = Key(path: url.standardizedFileURL.path, width: Int(size.width), height: Int(size.height))
        if let hit = cache[key] { return hit }
        if let running = inFlight[key] { return await running.value }

        let scale = NSScreen.main?.backingScaleFactor ?? 2
        let task = Task<NSImage?, Never> {
            await Self.generate(for: url, size: size, scale: scale)
        }
        inFlight[key] = task
        let image = await task.value
        inFlight[key] = nil
        if let image { cache[key] = image }
        return image
    }

    nonisolated private static func generate(for url: URL, size: CGSize, scale: CGFloat) async -> NSImage? {
        let request = QLThumbnailGenerator.Request(
            fileAt: url, size: size, scale: scale, representationTypes: .all)
        let didStart = url.startAccessingSecurityScopedResource()
        defer { if didStart { url.stopAccessingSecurityScopedResource() } }
        guard let representation = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
        else { return nil }
        return representation.nsImage
    }
}
