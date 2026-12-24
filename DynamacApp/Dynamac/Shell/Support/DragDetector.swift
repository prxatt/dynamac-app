//
//  DragDetector.swift
//  Dynamac — notices content being dragged toward the notch from other apps.
//
//  A global monitor watches left-mouse down/drag/up. A drag only counts once the
//  system drag pasteboard changed since the mouse went down and it holds a file
//  URL, a URL or a string. While such a drag is live, each crossing of the probe
//  region reports exactly one enter or exit.
//

import AppKit

final class DragDetector {
    var onDragEntersNotchRegion: (() -> Void)?
    var onDragExitsNotchRegion: (() -> Void)?
    var onDragMove: ((CGPoint) -> Void)?

    private let dragPasteboard: NSPasteboard = .init(name: .drag)
    private let notchRegion: CGRect

    private var monitor: Any?
    private var changeCountAtMouseDown = 0
    private var isContentDrag = false
    private var isInsideRegion = false

    init(notchRegion: CGRect) {
        self.notchRegion = notchRegion
    }

    deinit {
        stopMonitoring()
    }

    func startMonitoring() {
        stopMonitoring()
        monitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        ) { [weak self] event in
            self?.handle(event)
        }
    }

    func stopMonitoring() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        reset()
    }

    // MARK: - Event handling

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            reset()
            changeCountAtMouseDown = dragPasteboard.changeCount
        case .leftMouseDragged:
            if !isContentDrag {
                isContentDrag = dragPasteboard.changeCount != changeCountAtMouseDown && pasteboardHoldsContent()
            }
            guard isContentDrag else { return }
            track(NSEvent.mouseLocation)
        case .leftMouseUp:
            reset()
        default:
            break
        }
    }

    private func track(_ point: CGPoint) {
        onDragMove?(point)
        let inside = notchRegion.contains(point)
        if inside, !isInsideRegion {
            isInsideRegion = true
            onDragEntersNotchRegion?()
        } else if !inside, isInsideRegion {
            isInsideRegion = false
            onDragExitsNotchRegion?()
        }
    }

    private func pasteboardHoldsContent() -> Bool {
        let types = dragPasteboard.types ?? []
        let accepted: [NSPasteboard.PasteboardType] = [.fileURL, .URL, .string]
        return types.contains { accepted.contains($0) }
    }

    private func reset() {
        isContentDrag = false
        isInsideRegion = false
        changeCountAtMouseDown = 0
    }
}
