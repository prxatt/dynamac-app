//
//  DynamacStorage.swift
//  One place for install + data paths. Keeps Dynamac off random folders on disk.
//

import Foundation
#if canImport(Darwin)
import Darwin
#endif

enum DynamacStorage {
    /// Real user home (`/Users/you`) — not the sandbox container.
    /// `NSHomeDirectory()` and `homeDirectoryForCurrentUser` both point at the container when sandboxed.
    static var realUserHomeURL: URL {
        #if canImport(Darwin)
        if let pw = getpwuid(getuid()), pw.pointee.pw_dir != nil {
            return URL(fileURLWithPath: String(cString: pw.pointee.pw_dir), isDirectory: true)
        }
        #endif
        let user = NSUserName()
        if !user.isEmpty {
            return URL(fileURLWithPath: "/Users/\(user)", isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    /// Only supported install location (system Applications — stable TCC / Accessibility).
    static var canonicalInstallPath: String {
        "/Applications/Dynamac.app"
    }

    /// Sandboxed app data root: ~/Library/Containers/com.dynamac.app/.../Application Support/Dynamac
    static var appSupportRoot: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("Dynamac", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Run once at launch: drop stale temp files left by earlier runs.
    static func performMaintenance() {
        _ = appSupportRoot
        pruneContainerTemp(maxAge: 60 * 60 * 24)
    }

    private static func pruneContainerTemp(maxAge: TimeInterval) {
        let tmp = URL(fileURLWithPath: NSTemporaryDirectory())
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: tmp,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }
        let cutoff = Date().addingTimeInterval(-maxAge)
        for url in entries where url.lastPathComponent.hasPrefix("dynamac") {
            if let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
               date < cutoff
            {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }
}
