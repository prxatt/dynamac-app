//
//  SharingStateManager.swift
//  Dynamac — keeps the notch open while a share flow is on screen.
//
//  Share pickers and services present their own windows, which steal focus from
//  the notch. While any share interaction is active, `preventNotchClose` is true
//  and every close path (hover exit, outside click, Esc, swipe) consults it.
//

import AppKit
import Combine

extension Notification.Name {
    /// Posted when the last active share interaction ends.
    static let sharingDidFinish = Notification.Name("com.dynamac.app.sharingDidFinish")
}

@MainActor
final class SharingStateManager: ObservableObject {
    static let shared = SharingStateManager()

    /// True while at least one share interaction is active or a listen hold is on.
    @Published private(set) var preventNotchClose = false

    private var activeInteractions = 0
    private var listenHold = false
    private var retainedDelegates: [UUID: SharingLifecycleDelegate] = [:]

    private init() {}

    // MARK: Reference-counted interactions

    func beginInteraction() {
        activeInteractions += 1
        refresh()
    }

    func endInteraction() {
        activeInteractions = max(0, activeInteractions - 1)
        refresh()
    }

    /// Reserved for a future listen mode; nothing calls this today.
    func setListenHold(_ isHeld: Bool) {
        listenHold = isHeld
        refresh()
    }

    /// Nudges observers to close the notch if nothing is blocking it.
    func requestCloseIfReady() {
        guard !preventNotchClose else { return }
        NotificationCenter.default.post(name: .sharingDidFinish, object: nil)
    }

    // MARK: Delegates

    /// Creates a delegate that tracks one picker or service session. It is retained
    /// here until the session ends. `onEnd` runs exactly once when it does.
    func makeDelegate(onEnd: (() -> Void)? = nil) -> SharingLifecycleDelegate {
        let id = UUID()
        let ledger = BeginLedger()
        // The hold is taken once and released once, on hand-off or at the end.
        let release: () -> Void = { [weak self] in
            guard ledger.isHolding else { return }
            ledger.isHolding = false
            self?.endInteraction()
        }
        let delegate = SharingLifecycleDelegate(
            id: id,
            onEnd: { [weak self] in
                release()
                self?.retainedDelegates[id] = nil
                onEnd?()
            },
            onBegin: { [weak self] in
                ledger.isHolding = true
                self?.beginInteraction()
            },
            onFinish: nil
        )
        delegate.onHandOff = release
        retainedDelegates[id] = delegate
        return delegate
    }

    // MARK: State

    private func refresh() {
        let wasBlocking = preventNotchClose
        let isBlocking = activeInteractions > 0 || listenHold
        guard wasBlocking != isBlocking else { return }
        preventNotchClose = isBlocking
        if wasBlocking, !isBlocking {
            NotificationCenter.default.post(name: .sharingDidFinish, object: nil)
        }
    }

    private final class BeginLedger {
        var isHolding = false
    }
}
