import Combine
import Foundation

@MainActor
final class ShelfStateViewModel: ObservableObject {
    static let shared = ShelfStateViewModel()

    @Published private(set) var items: [ShelfItem]
    @Published var isLoading = false
    /// A short sentence when something could not be added, such as a file that is too large. Clears itself.
    @Published private(set) var notice: String?
    private var noticeTask: Task<Void, Never>?
    private var refusalObserver: NSObjectProtocol?

    private let persistence: ShelfPersistence
    private var pendingImports = 0

    var isEmpty: Bool { items.isEmpty }

    init(persistence: ShelfPersistence? = nil) {
        let store = persistence ?? .standard
        self.persistence = store
        self.items = store.load()
        refusalObserver = NotificationCenter.default.addObserver(forName: .shelfImportRefused, object: nil, queue: .main) { [weak self] note in
            let message = note.userInfo?["message"] as? String
            MainActor.assumeIsolated { if let message { self?.show(notice: message) } }
        }
    }

    private func show(notice message: String) {
        notice = message
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }

    // MARK: Mutations

    /// Appends items that are not already present (by identity key); existing items keep their place.
    func add(_ newItems: [ShelfItem]) {
        var seen = Set(items.compactMap(identityKey(for:)))
        var accepted: [ShelfItem] = []
        for item in newItems {
            guard let key = identityKey(for: item) else { accepted.append(item); continue }
            if seen.insert(key).inserted { accepted.append(item) }
        }
        guard !accepted.isEmpty else { return }
        commit(items + accepted)
    }

    func remove(_ item: ShelfItem) {
        guard let stored = items.first(where: { $0.id == item.id }) else { return }
        if stored.isTemporary, let url = resolvedURL(for: stored) {
            ShelfTemporaryFiles.remove(url)
        }
        commit(items.filter { $0.id != stored.id })
    }

    func remove(_ doomed: [ShelfItem]) {
        for item in doomed { remove(item) }
    }

    /// The single entry point for drops.
    func load(_ providers: [NSItemProvider]) {
        if providers.isEmpty { return }
        track { await ShelfDropImporter.items(from: providers) }
    }

    /// Imports files picked in a chooser through the same pipeline as drops.
    func load(fileURLs: [URL]) {
        guard !fileURLs.isEmpty else { return }
        track { await ShelfDropImporter.items(fromFileURLs: fileURLs) }
    }

    private func track(_ work: @escaping () async -> [ShelfItem]) {
        pendingImports += 1
        isLoading = true
        Task { [weak self] in
            let imported = await work()
            guard let self else { return }
            self.add(imported)
            self.pendingImports -= 1
            self.isLoading = self.pendingImports > 0
        }
    }

    // MARK: Bookmarks

    func updateBookmark(for item: ShelfItem, bookmark: Data) {
        guard let index = items.firstIndex(where: { $0.id == item.id }), items[index].isFile else { return }
        var copy = items
        copy[index].kind = .file(bookmark: bookmark)
        commit(copy)
    }

    /// Resolves a file item; a stale bookmark is rewritten one main-actor turn later so this is safe
    /// to call while a view is updating.
    func resolveFileURL(for item: ShelfItem) -> URL? {
        guard let data = item.bookmarkData, let resolution = ShelfBookmark.resolve(data) else { return nil }
        if let refreshed = resolution.refreshedBookmark {
            Task { @MainActor [weak self] in self?.updateBookmark(for: item, bookmark: refreshed) }
        }
        return resolution.url
    }

    func resolveAndUpdateBookmark(for item: ShelfItem) -> URL? {
        guard let data = item.bookmarkData, let resolution = ShelfBookmark.resolve(data) else { return nil }
        if let refreshed = resolution.refreshedBookmark { updateBookmark(for: item, bookmark: refreshed) }
        return resolution.url
    }

    func resolveFileURLs(for items: [ShelfItem]) -> [URL] {
        items.compactMap { resolveFileURL(for: $0) }
    }

    // MARK: Private

    private func resolvedURL(for item: ShelfItem) -> URL? {
        item.bookmarkData.flatMap { ShelfBookmark.resolve($0)?.url }
    }

    private func commit(_ newItems: [ShelfItem]) {
        items = newItems
        persistence.save(newItems)
    }

    /// Identity used for deduplication. Resolution failure falls back to the bookmark bytes.
    private func identityKey(for item: ShelfItem) -> String? {
        switch item.kind {
        case .file(let bookmark):
            if let url = ShelfBookmark.resolve(bookmark)?.url {
                return "file:" + url.standardizedFileURL.resolvingSymlinksInPath().path
            }
            return "bookmark:" + bookmark.base64EncodedString()
        case .link(let url):
            return "link:" + url.absoluteString
        case .text(let string):
            return "text:" + string
        }
    }
}
