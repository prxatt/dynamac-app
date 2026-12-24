import AppKit
import SwiftUI

/// Reports when the user scrolls with the wheel or trackpad over this area, without taking over the scrolling.
/// Used so a lyric list that follows the song steps aside while a person is reading ahead.
struct ScrollActivityMonitor: NSViewRepresentable {
    var onScroll: () -> Void

    func makeNSView(context: Context) -> TrackingView {
        let view = TrackingView()
        view.onScroll = onScroll
        return view
    }

    func updateNSView(_ view: TrackingView, context: Context) { view.onScroll = onScroll }

    static func dismantleNSView(_ view: TrackingView, coordinator: ()) { view.stop() }

    final class TrackingView: NSView {
        var onScroll: (() -> Void)?
        private var monitor: Any?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self, let window = self.window, event.window === window else { return event }
                let point = self.convert(event.locationInWindow, from: nil)
                if self.bounds.contains(point) { self.onScroll?() }
                return event
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
}
