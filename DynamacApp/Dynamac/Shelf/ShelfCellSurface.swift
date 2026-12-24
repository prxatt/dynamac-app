import AppKit
import Defaults
import SwiftUI

/// Transparent AppKit layer over a cell. It owns clicks, the context menu and the native drag
/// session, which SwiftUI cannot express (multi-item drags, source operation masks, end callbacks).
struct ShelfCellSurface: NSViewRepresentable {
    let item: ShelfItem
    let dragImage: NSImage?

    func makeNSView(context: Context) -> ShelfCellSurfaceView {
        let view = ShelfCellSurfaceView()
        view.item = item
        view.dragImage = dragImage
        return view
    }

    func updateNSView(_ view: ShelfCellSurfaceView, context: Context) {
        view.item = item
        view.dragImage = dragImage
    }
}

final class ShelfCellSurfaceView: NSView, NSDraggingSource {
    var item: ShelfItem?
    var dragImage: NSImage?

    private var mouseDownEvent: NSEvent?
    private var dragStarted = false
    private var draggedItems: [ShelfItem] = []
    private var scopedURLs: [URL] = []

    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func isAccessibilityElement() -> Bool { false }

    // MARK: Clicks

    override func mouseDown(with event: NSEvent) {
        guard let item else { return }
        if event.modifierFlags.contains(.control) {
            ShelfActions.presentMenu(for: item, in: self, event: event)
            return
        }
        mouseDownEvent = event
        dragStarted = false

        let selection = ShelfSelectionModel.shared
        let flags = event.modifierFlags
        if flags.contains(.command) {
            selection.toggle(item.id)
        } else if flags.contains(.shift) {
            selection.selectRange(to: item.id, in: ShelfStateViewModel.shared.items.map(\.id))
        } else if !selection.isSelected(item.id) {
            selection.select(only: item.id)
        }

        if event.clickCount == 2, !flags.contains(.command), !flags.contains(.shift) {
            let selected = selection.selectedItems(in: ShelfStateViewModel.shared.items)
            ShelfActions(items: selected, anchor: self).open()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let item else { return }
        ShelfActions.presentMenu(for: item, in: self, event: event)
    }

    // MARK: Drag out

    override func mouseDragged(with event: NSEvent) {
        guard !dragStarted, let origin = mouseDownEvent, item != nil else { return }
        let dx = event.locationInWindow.x - origin.locationInWindow.x
        let dy = event.locationInWindow.y - origin.locationInWindow.y
        guard hypot(dx, dy) > 3 else { return }
        dragStarted = true
        beginDrag(with: origin)
    }

    override func mouseUp(with event: NSEvent) {
        mouseDownEvent = nil
    }

    private func beginDrag(with event: NSEvent) {
        guard let item else { return }
        let state = ShelfStateViewModel.shared
        let selection = ShelfSelectionModel.shared
        let multi = selection.isSelected(item.id) ? selection.selectedItems(in: state.items) : []
        draggedItems = multi.count > 1 ? multi : [item]

        let image = dragImage ?? fallbackImage()
        let point = convert(event.locationInWindow, from: nil)
        var dragItems: [NSDraggingItem] = []
        for (index, dragged) in draggedItems.enumerated() {
            guard let writer = pasteboardItem(for: dragged) else { continue }
            let dragItem = NSDraggingItem(pasteboardWriter: writer)
            let offset = CGFloat(min(index, 4)) * 5
            let frame = NSRect(
                x: point.x - image.size.width / 2 + offset,
                y: point.y - image.size.height / 2 - offset,
                width: image.size.width, height: image.size.height)
            dragItem.setDraggingFrame(frame, contents: image)
            dragItems.append(dragItem)
        }
        guard !dragItems.isEmpty else { return }
        selection.setDragging(true)
        beginDraggingSession(with: dragItems, event: event, source: self)
    }

    private func fallbackImage() -> NSImage {
        NSImage(systemSymbolName: "doc", accessibilityDescription: nil) ?? NSImage(size: NSSize(width: 56, height: 56))
    }

    private func pasteboardItem(for item: ShelfItem) -> NSPasteboardItem? {
        let board = NSPasteboardItem()
        switch item.kind {
        case .file:
            let state = ShelfStateViewModel.shared
            if let url = state.resolveFileURL(for: item) {
                if url.startAccessingSecurityScopedResource() { scopedURLs.append(url) }
                board.setString(url.absoluteString, forType: .fileURL)
                board.setString(url.path, forType: .string)
            } else {
                board.setString(ShelfItemPresentation.make(for: item, fileURL: nil).name, forType: .string)
            }
        case .text(let string):
            board.setString(string, forType: .string)
        case .link(let url):
            board.setString(url.absoluteString, forType: .URL)
            board.setString(url.absoluteString, forType: .string)
        }
        return board
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        Self.operationMask(copyOnly: Defaults[.copyOnDrag], context: context)
    }

    static func operationMask(copyOnly: Bool, context: NSDraggingContext) -> NSDragOperation {
        if copyOnly { return .copy }
        return context == .outsideApplication ? [.copy, .move] : [.copy, .move, .generic]
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        for url in scopedURLs { url.stopAccessingSecurityScopedResource() }
        scopedURLs = []
        let finished = draggedItems
        draggedItems = []
        mouseDownEvent = nil
        MainActor.assumeIsolated {
            ShelfSelectionModel.shared.setDragging(false)
            if Defaults[.autoRemoveShelfItems], !operation.isEmpty {
                let state = ShelfStateViewModel.shared
                state.remove(finished)
                ShelfSelectionModel.shared.prune(keeping: Set(state.items.map(\.id)))
            }
        }
    }
}
