import AppKit
@preconcurrency import Quartz

/// Shows the selection in the system Quick Look panel and keeps it in sync while it is open.
@MainActor
final class ShelfQuickLook: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    static let shared = ShelfQuickLook()

    private var previewURLs: [URL] = []
    private var scopedURLs: [URL] = []
    private var closeObserver: NSObjectProtocol?

    private override init() { super.init() }

    var isVisible: Bool { QLPreviewPanel.sharedPreviewPanelExists() && QLPreviewPanel.shared().isVisible }

    /// Previews the current selection; closes the panel if it maps to nothing previewable.
    func showSelection() {
        guard collect() else { return }
        guard let panel = QLPreviewPanel.shared() else { return }
        panel.dataSource = self
        panel.delegate = self
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
        if closeObserver == nil {
            closeObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: panel, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.releaseScopes() }
            }
        }
    }

    /// Re-targets an already open panel after the selection changed.
    func selectionDidChange() {
        guard isVisible, let panel = QLPreviewPanel.shared(), panel.dataSource === self else { return }
        if collect() {
            panel.reloadData()
        } else {
            hide()
        }
    }

    func hide() {
        if QLPreviewPanel.sharedPreviewPanelExists() { QLPreviewPanel.shared().orderOut(nil) }
        releaseScopes()
    }

    /// Resolved file URL, else link URL, else skipped.
    private func collect() -> Bool {
        let state = ShelfStateViewModel.shared
        let selected = ShelfSelectionModel.shared.selectedItems(in: state.items)
        releaseScopes()
        var urls: [URL] = []
        for item in selected {
            switch item.kind {
            case .file:
                if let url = state.resolveFileURL(for: item) {
                    if url.startAccessingSecurityScopedResource() { scopedURLs.append(url) }
                    urls.append(url)
                }
            case .link(let url):
                urls.append(url)
            case .text:
                break
            }
        }
        previewURLs = urls
        return !urls.isEmpty
    }

    private func releaseScopes() {
        for url in scopedURLs { url.stopAccessingSecurityScopedResource() }
        scopedURLs = []
    }

    // MARK: QLPreviewPanelDataSource

    nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated { previewURLs.count }
    }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        MainActor.assumeIsolated {
            previewURLs.indices.contains(index) ? previewURLs[index] as NSURL : nil
        }
    }
}
