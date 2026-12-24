//
//  NSScreenUUIDCache.swift
//  Dynamac — stable display identity.
//
//  Display names are not unique or stable, so every per-screen decision in the
//  shell is keyed by the CoreGraphics display UUID. NSScreen objects are replaced
//  after wake or reconfiguration, so callers look screens up through this cache
//  instead of holding on to them.
//

import AppKit
import CoreGraphics

extension NSScreen {
    /// The CoreGraphics display UUID, which survives reboots and re-plugging.
    /// Nil when the device description carries no screen number.
    var displayUUID: String? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        guard let number = deviceDescription[key] as? NSNumber else { return nil }
        let displayID = number.uint32Value
        guard let unmanaged = CGDisplayCreateUUIDFromDisplayID(displayID) else { return nil }
        let uuid = unmanaged.takeRetainedValue()
        guard let text = CFUUIDCreateString(nil, uuid) as String? else { return nil }
        return text
    }

    @MainActor
    static func screen(withUUID uuid: String) -> NSScreen? {
        NSScreenUUIDCache.shared.screen(forUUID: uuid)
    }

    @MainActor
    static var screensByUUID: [String: NSScreen] {
        NSScreenUUIDCache.shared.snapshot
    }
}

/// Lookup table rebuilt whenever the screen parameters change.
@MainActor
final class NSScreenUUIDCache {
    static let shared = NSScreenUUIDCache()

    private var table: [String: NSScreen] = [:]
    private var observer: NSObjectProtocol?

    private init() {
        rebuild()
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        }
    }

    var snapshot: [String: NSScreen] { table }

    func screen(forUUID uuid: String) -> NSScreen? {
        if let hit = table[uuid] { return hit }
        // A miss can mean the table is stale; rebuild once before giving up.
        rebuild()
        return table[uuid]
    }

    private func rebuild() {
        var fresh: [String: NSScreen] = [:]
        for screen in NSScreen.screens {
            if let uuid = screen.displayUUID { fresh[uuid] = screen }
        }
        table = fresh
    }
}
