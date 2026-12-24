import AppKit
import OSLog
import UniformTypeIdentifiers

/// Context-menu actions for the selected shelf items. One instance lives as long as its menu
/// (retained through `retainActionTarget`) and any work started from it.
@MainActor
final class ShelfActions {
    private static let log = Logger(subsystem: "com.dynamac.app", category: "ShelfActions")
    private static var clipboardScopes: [URL] = []

    private let state = ShelfStateViewModel.shared
    private let items: [ShelfItem]
    private weak var anchor: NSView?
    private let menuTarget = ShelfMenuTarget()

    init(items: [ShelfItem], anchor: NSView?) {
        self.items = items
        self.anchor = anchor
    }

    // MARK: Menu

    /// Selects the clicked cell if needed, then pops up the menu for the selection.
    static func presentMenu(for clicked: ShelfItem, in view: NSView, event: NSEvent) {
        let selection = ShelfSelectionModel.shared
        if !selection.isSelected(clicked.id) { selection.select(only: clicked.id) }
        let selected = selection.selectedItems(in: ShelfStateViewModel.shared.items)
        guard !selected.isEmpty else { return }
        let actions = ShelfActions(items: selected, anchor: view)
        let menu = actions.makeMenu()
        menu.retainActionTarget(actions)
        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }

    private var fileURLs: [URL] { state.resolveFileURLs(for: items.filter(\.isFile)) }
    private var imageURLs: [URL] { fileURLs.filter(ShelfImageTools.isImage) }
    private var hasFiles: Bool { items.contains(where: \.isFile) }
    private var hasLinks: Bool { items.contains { if case .link = $0.kind { true } else { false } } }

    private func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
    }

    private var openableFiles: [URL] { fileURLs.filter { !isDirectory($0) } }

    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let target = menuTarget
        let canOpen = !openableFiles.isEmpty || hasLinks || items.contains(where: isText)

        if canOpen {
            menu.addShelfItem("Open", target: target) { [self] in open() }
            if let sample = openableFiles.first {
                let submenuItem = NSMenuItem(title: "Open With", action: nil, keyEquivalent: "")
                submenuItem.submenu = openWithMenu(for: sample)
                menu.addItem(submenuItem)
            }
        }
        if hasFiles {
            menu.addShelfItem("Show in Finder", target: target) { [self] in showInFinder() }
        }
        if hasFiles || hasLinks {
            menu.addShelfItem("Quick Look", target: target) { ShelfQuickLook.shared.showSelection() }
            menu.addShelfItem("Quick Look", target: target, alternate: true) { ShelfQuickLook.shared.showSelection() }
        }
        menu.addItem(.separator())
        menu.addShelfItem("AirDrop", target: target) { [self] in airDrop() }
        menu.addShelfItem("Share...", target: target) { [self] in share() }

        if !imageURLs.isEmpty {
            menu.addItem(.separator())
            let imageItem = NSMenuItem(title: "Image Actions", action: nil, keyEquivalent: "")
            imageItem.submenu = imageMenu()
            menu.addItem(imageItem)
        }
        if hasFiles {
            menu.addItem(.separator())
            menu.addShelfItem("Compress", target: target) { [self] in compress() }
            if items.count == 1, items[0].isFile {
                menu.addShelfItem("Rename", target: target) { [self] in rename() }
            }
        }
        menu.addItem(.separator())
        menu.addShelfItem("Copy", target: target) { [self] in copy() }
        menu.addShelfItem("Copy Path", target: target, alternate: true, enabled: hasFiles) { [self] in copyPaths() }
        menu.addItem(.separator())
        menu.addShelfItem("Remove", target: target) { [self] in remove() }
        return menu
    }

    private func isText(_ item: ShelfItem) -> Bool {
        if case .text = item.kind { true } else { false }
    }

    private func imageMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let target = menuTarget
        let images = imageURLs
        if images.count == 1 {
            menu.addShelfItem("Remove Background", target: target) { [self] in removeBackground(images[0]) }
            menu.addShelfItem("Convert Image...", target: target) { [self] in convertImage(images[0]) }
        }
        menu.addShelfItem("Create PDF", target: target) { [self] in createPDF(images) }
        return menu
    }

    // MARK: Open

    func open() {
        let workspace = NSWorkspace.shared
        for item in items {
            switch item.kind {
            case .file:
                guard let url = state.resolveFileURL(for: item), !isDirectory(url) else { continue }
                url.accessSecurityScopedResource { _ = workspace.open($0) }
            case .link(let url):
                workspace.open(url)
            case .text(let string):
                placeOnPasteboard(string)
            }
        }
    }

    private func openWithMenu(for sample: URL) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let workspace = NSWorkspace.shared
        let defaultApp = workspace.urlForApplication(toOpen: sample)
        var apps = workspace.urlsForApplications(toOpen: sample)
        if let defaultApp { apps.removeAll { $0 == defaultApp } }
        apps.sort { appName($0).localizedStandardCompare(appName($1)) == .orderedAscending }

        func add(_ appURL: URL, suffix: String = "") {
            let icon = workspace.icon(forFile: appURL.path)
            icon.size = NSSize(width: 16, height: 16)
            menu.addShelfItem(appName(appURL) + suffix, target: menuTarget, icon: icon) { [self] in
                openSelection(with: appURL)
            }
        }

        if let defaultApp {
            add(defaultApp, suffix: " (default)")
            if !apps.isEmpty { menu.addItem(.separator()) }
        }
        apps.forEach { add($0) }
        if defaultApp == nil && apps.isEmpty {
            menu.addShelfItem("No Compatible Apps Found", target: menuTarget, enabled: false) {}
        }
        menu.addItem(.separator())
        menu.addShelfItem("Other...", target: menuTarget) { [self] in chooseApplication() }
        return menu
    }

    private func appName(_ url: URL) -> String {
        FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    private func openSelection(with appURL: URL) {
        let urls = openableFiles + items.compactMap { item -> URL? in
            if case .link(let url) = item.kind { return url }
            return nil
        }
        guard !urls.isEmpty else { return }
        let scoped = openableFiles.filter { $0.startAccessingSecurityScopedResource() }
        NSWorkspace.shared.open(urls, withApplicationAt: appURL, configuration: NSWorkspace.OpenConfiguration()) { _, _ in
            for url in scoped { url.stopAccessingSecurityScopedResource() }
        }
    }

    private func chooseApplication() {
        let chooser = ApplicationChooser(recommended: Set(NSWorkspace.shared.urlsForApplications(
            toOpen: openableFiles.first ?? URL(fileURLWithPath: "/"))))
        guard let appURL = chooser.run() else { return }
        openSelection(with: appURL)
    }

    // MARK: Finder, sharing, clipboard

    private func showInFinder() {
        let urls = fileURLs
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    private func airDrop() {
        guard let (shareItems, temporary) = shareableItems(rawTextAllowed: false) else { return }
        Task { await QuickShareService.shared.shareFilesOrText(
            shareItems, using: .airDrop, from: anchor, temporaryFiles: temporary) }
    }

    private func share() {
        if items.count == 1, case .text(let string) = items[0].kind {
            Task { await QuickShareService.shared.shareFilesOrText(
                [string], using: .systemShareMenu, from: anchor, temporaryFiles: []) }
            return
        }
        guard let (shareItems, _) = shareableItems(rawTextAllowed: true) else { return }
        Task { await QuickShareService.shared.shareFilesOrText(
            shareItems, using: .systemShareMenu, from: anchor, temporaryFiles: []) }
    }

    /// Files stay as they are. Text and links become temporary files when `rawTextAllowed` is false.
    private func shareableItems(rawTextAllowed: Bool) -> ([Any], [URL])? {
        var result: [Any] = []
        var temporary: [URL] = []
        for item in items {
            switch item.kind {
            case .file:
                if let url = state.resolveFileURL(for: item) { result.append(url) }
            case .text(let string):
                if rawTextAllowed {
                    result.append(string)
                } else if let file = try? ShelfTemporaryFiles.write(Data(string.utf8), named: "Text.txt") {
                    result.append(file)
                    temporary.append(file)
                }
            case .link(let url):
                if rawTextAllowed {
                    result.append(url)
                } else if let file = try? makeWebloc(for: url) {
                    result.append(file)
                    temporary.append(file)
                }
            }
        }
        return result.isEmpty ? nil : (result, temporary)
    }

    private func makeWebloc(for url: URL) throws -> URL {
        let data = try PropertyListSerialization.data(
            fromPropertyList: ["URL": url.absoluteString], format: .xml, options: 0)
        let name = (url.host().flatMap { $0.isEmpty ? nil : $0 } ?? "Link") + ".webloc"
        return try ShelfTemporaryFiles.write(data, named: name)
    }

    private func copy() {
        let board = NSPasteboard.general
        board.clearContents()
        Self.clipboardScopes.forEach { $0.stopAccessingSecurityScopedResource() }
        Self.clipboardScopes = []
        if hasFiles {
            let urls = fileURLs
            Self.clipboardScopes = urls.filter { $0.startAccessingSecurityScopedResource() }
            board.writeObjects(urls as [NSURL])
        } else {
            let names = items.map { ShelfItemPresentation.make(for: $0, fileURL: nil).name }
            board.setString(names.joined(separator: "\n"), forType: .string)
        }
    }

    private func copyPaths() {
        let paths = fileURLs.map(\.path)
        guard !paths.isEmpty else { return }
        placeOnPasteboard(paths.joined(separator: "\n"))
    }

    /// The one place plain text goes to the general pasteboard. Any file URLs a previous copy
    /// left there are gone afterwards, so their security scopes are released too.
    private func placeOnPasteboard(_ text: String) {
        Self.clipboardScopes.forEach { $0.stopAccessingSecurityScopedResource() }
        Self.clipboardScopes = []
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(text, forType: .string)
    }

    private func remove() {
        state.remove(items)
        ShelfSelectionModel.shared.prune(keeping: Set(state.items.map(\.id)))
    }

    // MARK: Rename

    private func rename() {
        guard let item = items.first, let url = state.resolveFileURL(for: item) else { return }
        let didStart = url.startAccessingSecurityScopedResource()
        defer { if didStart { url.stopAccessingSecurityScopedResource() } }

        let panel = NSSavePanel()
        panel.title = "Rename File"
        panel.prompt = "Rename"
        panel.directoryURL = url.deletingLastPathComponent()
        panel.nameFieldStringValue = url.lastPathComponent
        panel.canCreateDirectories = false
        guard panel.runModal() == .OK, let destination = panel.url, destination != url else { return }

        let destinationScope = destination.startAccessingSecurityScopedResource()
        defer { if destinationScope { destination.stopAccessingSecurityScopedResource() } }
        do {
            let fm = FileManager.default
            if fm.fileExists(atPath: destination.path) {
                _ = try fm.replaceItemAt(destination, withItemAt: url)
            } else {
                try fm.moveItem(at: url, to: destination)
            }
            state.updateBookmark(for: item, bookmark: try ShelfBookmark.make(for: destination))
        } catch {
            Self.log.error("Rename failed: \(error.localizedDescription, privacy: .public)")
        }
        ShelfWindowFocus.restore()
    }

    // MARK: Compress

    private func compress() {
        let fileItems = items.filter(\.isFile)
        let urls = state.resolveFileURLs(for: fileItems)
        guard urls.count == fileItems.count else {
            alert("Couldn't create ZIP", "A selected file is unavailable.")
            return
        }
        Task {
            let scoped = urls.filter { $0.startAccessingSecurityScopedResource() }
            defer { for url in scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let zip = try await ShelfArchive.makeZip(from: urls)
                if !addTemporaryFile(zip) { NSWorkspace.shared.activateFileViewerSelecting([zip]) }
            } catch is CancellationError {
            } catch {
                alert("Couldn't create ZIP", error.localizedDescription)
            }
        }
    }

    // MARK: Images

    private func removeBackground(_ url: URL) {
        Task {
            do { addTemporaryFile(try await ShelfImageTools.removeBackground(from: url)) }
            catch { alert("Background Removal Failed", error.localizedDescription) }
        }
    }

    private func convertImage(_ url: URL) {
        guard let options = ConvertImageDialog.run() else { return }
        Task {
            do { addTemporaryFile(try await ShelfImageTools.convert(url, options: options)) }
            catch { alert("Image Conversion Failed", error.localizedDescription) }
        }
    }

    private func createPDF(_ urls: [URL]) {
        Task {
            do { addTemporaryFile(try await ShelfImageTools.createPDF(from: urls)) }
            catch { alert("PDF Creation Failed", error.localizedDescription) }
        }
    }

    @discardableResult
    private func addTemporaryFile(_ url: URL) -> Bool {
        do {
            let bookmark = try ShelfBookmark.make(for: url)
            state.add([ShelfItem(kind: .file(bookmark: bookmark), isTemporary: true)])
            return true
        } catch {
            Self.log.error("Could not add generated file: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    private func alert(_ title: String, _ message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.informativeText = message
        alert.messageText = title
        alert.runModal()
        ShelfWindowFocus.restore()
    }
}
