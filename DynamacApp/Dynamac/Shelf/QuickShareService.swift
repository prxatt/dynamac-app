import AppKit
import Combine
import OSLog
import UniformTypeIdentifiers

@MainActor
class QuickShareService: ObservableObject {
    static let shared = QuickShareService()

    @Published var availableProviders: [QuickShareProvider] = [.airDrop, .systemShareMenu]
    @Published var isPickerOpen = false

    private let log = Logger(subsystem: "com.dynamac.app", category: "QuickShare")
    private var servicesByID: [String: NSSharingService] = [:]
    private var activePickers: [UUID: NSSharingServicePicker] = [:]

    private var didDiscover = false

    /// Service discovery decodes every icon, so it waits until something actually needs the list.
    func ensureDiscovered() async {
        guard !didDiscover else { return }
        didDiscover = true
        await discoverAvailableProviders()
    }

    /// A small PNG: system icons carry huge multi-resolution representations that must not be kept around.
    private static func compactIcon(_ image: NSImage?) -> Data? {
        guard let image else { return nil }
        let side = 108
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side), from: .zero, operation: .copy, fraction: 1)
        return rep.representation(using: .png, properties: [:])
    }

    // MARK: Discovery

    func discoverAvailableProviders() async {
        let found = await withTimeout(seconds: 2) { [weak self] in
            await self?.probeProviders()
        }
        if let found {
            availableProviders = found
        } else if availableProviders.isEmpty {
            availableProviders = [.airDrop, .systemShareMenu]
        }
    }

    /// Runs `work`, giving up after `seconds`; the result is delivered exactly once.
    private func withTimeout<T: Sendable>(seconds: Double, _ work: @escaping @MainActor () async -> T?) async -> T? {
        await withCheckedContinuation { continuation in
            let gate = ResumeOnce(continuation)
            Task { @MainActor in gate.resume(await work()) }
            Task {
                try? await Task.sleep(for: .seconds(seconds))
                gate.resume(nil)
            }
        }
    }

    private func probeProviders() async -> [QuickShareProvider]? {
        let probeFile = try? ShelfTemporaryFiles.write(Data("Dynamac".utf8), named: "Probe.txt")
        defer { if let probeFile { ShelfTemporaryFiles.remove(probeFile) } }

        var probes: [Any] = [URL(string: "https://example.com") as Any, "Dynamac"]
        if let probeFile { probes.insert(probeFile, at: 0) }

        var providers: [QuickShareProvider] = []
        var cache: [String: NSSharingService] = [:]

        if let airDrop = NSSharingService(named: .sendViaAirDrop) {
            cache[QuickShareProvider.airDropID] = airDrop
        }
        providers.append(QuickShareProvider(
            id: QuickShareProvider.airDropID,
            imageData: Self.compactIcon(cache[QuickShareProvider.airDropID]?.image)))

        for service in NSSharingService.sharingServices(forItems: probes) {
            let title = service.title
            guard !title.isEmpty,
                  title != QuickShareProvider.airDropID,
                  title != QuickShareProvider.systemShareMenuID,
                  cache[title] == nil
            else { continue }
            cache[title] = service
            providers.append(QuickShareProvider(
                id: title,
                imageData: Self.compactIcon(service.image),
                supportsRawText: service.canPerform(withItems: ["Dynamac"])))
        }
        providers.append(.systemShareMenu)
        servicesByID = cache
        return providers
    }

    // MARK: Picking files

    func showFilePicker(for provider: QuickShareProvider, from view: NSView?) async {
        SharingStateManager.shared.beginInteraction()
        isPickerOpen = true
        let panel = NSOpenPanel()
        panel.title = "Select Files for \(provider.id)"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        let response = panel.runModal()
        let urls = response == .OK ? panel.urls : []

        SharingStateManager.shared.endInteraction()
        isPickerOpen = false
        ShelfWindowFocus.restore()

        guard !urls.isEmpty else { return }
        await shareFilesOrText(urls, using: provider, from: view, temporaryFiles: [])
    }

    // MARK: Sharing

    func shareViaAirDrop(_ urls: [URL], from view: NSView?) async {
        await shareFilesOrText(urls, using: .airDrop, from: view, temporaryFiles: [])
    }

    /// `items` holds file URLs, web URLs and strings. `temporaryFiles` are deleted when the share ends.
    func shareFilesOrText(
        _ items: [Any], using provider: QuickShareProvider, from view: NSView?, temporaryFiles: [URL]
    ) async {
        let scoped = items.compactMap { $0 as? URL }.filter(\.isFileURL)
            .filter { $0.startAccessingSecurityScopedResource() }

        let pickerKey = PickerKey()
        let delegate = SharingStateManager.shared.makeDelegate(onEnd: { [weak self] in
            for url in scoped { url.stopAccessingSecurityScopedResource() }
            for url in temporaryFiles { ShelfTemporaryFiles.remove(url) }
            Task { @MainActor in self?.activePickers[pickerKey.id] = nil }
        })

        guard !items.isEmpty else {
            delegate.cancelBeforePresentation()
            return
        }

        if let service = serviceIfAble(for: provider, items: items) {
            service.delegate = delegate
            delegate.markServiceBegan()
            service.perform(withItems: items)
            delegate.handOff()
            return
        }

        guard let anchor = view ?? NSApp.keyWindow?.contentView else {
            log.error("No anchor available for share picker")
            delegate.cancelBeforePresentation()
            return
        }
        let picker = NSSharingServicePicker(items: items)
        picker.delegate = delegate
        activePickers[pickerKey.id] = picker
        delegate.markPickerBegan()
        picker.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
    }

    private func serviceIfAble(for provider: QuickShareProvider, items: [Any]) -> NSSharingService? {
        if provider.isSystemShareMenu { return nil }
        let service: NSSharingService?
        if provider.isAirDrop {
            // A new instance per send: reusing one would replace the delegate of a transfer still running.
            service = NSSharingService(named: .sendViaAirDrop)
        } else {
            service = servicesByID[provider.id]
        }
        guard let service, service.canPerform(withItems: items) else { return nil }
        return service
    }

    /// Dropped files are copied to the inbox first, web URLs go as URLs, and the first dropped text
    /// goes as a string (or as a temporary Text.txt for providers without raw-text support).
    func shareDroppedFiles(_ providers: [NSItemProvider], using provider: QuickShareProvider, from view: NSView?) async {
        var items: [Any] = []
        var temporary: [URL] = []
        var text: String?

        for dropped in providers {
            if let owned = await dropped.convertToOwnedFileURL() {
                items.append(owned)
            } else if let url = await dropped.extractURL(), !url.isFileURL {
                items.append(url)
            } else if text == nil, let string = await dropped.extractText() {
                text = string
            }
        }
        if let text {
            if provider.supportsRawText {
                items.append(text)
            } else if let file = try? ShelfTemporaryFiles.write(Data(text.utf8), named: "Text.txt") {
                items.append(file)
                temporary.append(file)
            }
        }
        guard !items.isEmpty else { return }
        await shareFilesOrText(items, using: provider, from: view, temporaryFiles: temporary)
    }
}

private final class PickerKey: @unchecked Sendable {
    let id = UUID()
}

/// Resumes a continuation at most once, whichever caller gets there first.
private final class ResumeOnce<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T?, Never>?

    init(_ continuation: CheckedContinuation<T?, Never>) { self.continuation = continuation }

    func resume(_ value: T?) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(returning: value)
    }
}

enum ShelfWindowFocus {
    /// Hands key focus back to the notch window after a modal chooser closes.
    @MainActor static func restore() {
        NSApp.windows.first { $0 is DynamacNotchWindow }?.makeKey()
    }
}
