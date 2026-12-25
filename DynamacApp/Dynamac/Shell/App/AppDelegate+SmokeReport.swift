//
//  AppDelegate+SmokeReport.swift
//  Dynamac — JSON state snapshot for scripts and tooling.
//

import AppKit

extension AppDelegate {
    /// Writes the notch and window state atomically to three locations so tooling
    /// can find it regardless of sandboxing: /tmp, the temp directory, and
    /// Application Support/Dynamac/smoke.json.
    func writeSmokeReport(tag: String) {
        let frame = window?.frame
        let report: [String: Any] = [
            "tag": tag,
            "pid": ProcessInfo.processInfo.processIdentifier,
            "bundle": Bundle.main.bundlePath,
            "notchState": vm.notchState == .open ? "open" : "closed",
            "windowAlpha": window?.alphaValue ?? -1,
            "windowIgnoresMouse": window?.ignoresMouseEvents ?? true,
            "windowCanBecomeKey": window?.canBecomeKey ?? false,
            "isKeyWindow": window?.isKeyWindow ?? false,
            "acceptsMouseMoved": window?.acceptsMouseMovedEvents ?? false,
            "frameX": frame?.origin.x ?? -1,
            "frameY": frame?.origin.y ?? -1,
            "frameW": frame?.size.width ?? -1,
            "frameH": frame?.size.height ?? -1,
            "ts": Date().timeIntervalSince1970,
            "agents": AgentsStatusBoard.shared.snapshots.map { "\($0.tool.rawValue): \($0.state.label)" },
            "displayAgents": AgentsStatusBoard.shared.displayAgents.map { "\($0.tool.rawValue): \($0.state.label)" },
        ]
        writeSmokeImage()
        guard let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted]) else {
            return
        }

        // Development tooling only (DYNAMAC_SMOKE_REPORT set); never written for ordinary users.
        var destinations = [
            URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dynamac-smoke.json"),
        ]
        if let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            destinations.append(
                support.appendingPathComponent("Dynamac", isDirectory: true).appendingPathComponent("smoke.json")
            )
        }
        for url in destinations {
            try? FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try? data.write(to: url, options: .atomic)
        }
    }

    /// A picture of the notch panel's own content, drawn by the app itself, so tooling can look at it without
    /// screen-recording permission. Development only (same guard as the report).
    private func writeSmokeImage() {
        guard let view = window?.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("dynamac-smoke.png"), options: .atomic)
    }
}
