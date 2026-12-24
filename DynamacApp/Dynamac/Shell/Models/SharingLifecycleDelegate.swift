//
//  SharingLifecycleDelegate.swift
//  Dynamac — one share session's begin/end bookkeeping.
//

import AppKit

/// Tracks a single `NSSharingServicePicker` or `NSSharingService` session.
/// It begins at most once and ends exactly once, whichever of completion,
/// failure, an empty picker dismissal or `cancelBeforePresentation()` comes first.
@MainActor
final class SharingLifecycleDelegate: NSObject, NSSharingServiceDelegate, NSSharingServicePickerDelegate {
    let id: UUID

    private let onEnd: () -> Void
    private let onBegin: (() -> Void)?
    private let onFinish: (() -> Void)?

    /// Called when the share moves into its own system window and no longer needs the notch.
    var onHandOff: (() -> Void)?

    private var hasBegun = false
    private var hasEnded = false

    init(
        id: UUID,
        onEnd: @escaping () -> Void,
        onBegin: (() -> Void)? = nil,
        onFinish: (() -> Void)? = nil
    ) {
        self.id = id
        self.onEnd = onEnd
        self.onBegin = onBegin
        self.onFinish = onFinish
        super.init()
    }

    // MARK: Manual lifecycle marks

    func markPickerBegan() {
        begin()
    }

    func markServiceBegan() {
        begin()
    }

    /// The service now shows its own window (AirDrop, Mail, Messages). The session stays
    /// alive until it finishes, so its files are kept, but the notch is free to close.
    func handOff() {
        guard hasBegun, !hasEnded else { return }
        onHandOff?()
    }

    /// Releases the session when sharing is abandoned before anything was presented.
    func cancelBeforePresentation() {
        end()
    }

    // MARK: NSSharingServicePickerDelegate

    func sharingServicePicker(
        _ sharingServicePicker: NSSharingServicePicker,
        sharingServicesForItems items: [Any],
        proposedSharingServices proposedServices: [NSSharingService]
    ) -> [NSSharingService] {
        proposedServices
    }

    func sharingServicePicker(
        _ sharingServicePicker: NSSharingServicePicker,
        delegateFor sharingService: NSSharingService
    ) -> NSSharingServiceDelegate? {
        self
    }

    func sharingServicePicker(
        _ sharingServicePicker: NSSharingServicePicker,
        didChoose service: NSSharingService?
    ) {
        if service == nil {
            end()
        } else {
            begin()
            handOff()
        }
    }

    // MARK: NSSharingServiceDelegate

    func sharingService(_ sharingService: NSSharingService, willShareItems items: [Any]) {
        begin()
    }

    func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
        finish()
    }

    func sharingService(
        _ sharingService: NSSharingService,
        didFailToShareItems items: [Any],
        error: Error
    ) {
        finish()
    }

    // MARK: Internals

    private func begin() {
        guard !hasBegun, !hasEnded else { return }
        hasBegun = true
        onBegin?()
    }

    private func finish() {
        guard !hasEnded else { return }
        onFinish?()
        end()
    }

    private func end() {
        guard !hasEnded else { return }
        hasEnded = true
        onEnd()
    }
}
