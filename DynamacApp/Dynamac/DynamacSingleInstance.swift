//
//  DynamacSingleInstance.swift
//  Dynamac — only one process, one menu-bar item, one notch window.
//
//  Policy: the process currently launching always wins. Older copies are terminated.
//

import AppKit

enum DynamacSingleInstance {
    static let activateNotification = Notification.Name("com.dynamac.app.activateAndPresent")

    /// Terminates every other Dynamac process, then continues launch.
    @MainActor
    static func claimOrHandOff() -> Bool {
        // Non-blocking: terminate peers; force stragglers on a short backstop.
        for app in peerApps() {
            app.terminate()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            for app in peerApps() {
                app.forceTerminate()
            }
        }
        return true
    }

    @MainActor
    static func terminateOtherCopies(force: Bool = false) {
        for app in peerApps() {
            if force {
                app.forceTerminate()
            } else {
                app.terminate()
            }
        }
    }

    private static func peerApps() -> [NSRunningApplication] {
        guard let bid = Bundle.main.bundleIdentifier else { return [] }
        let mine = ProcessInfo.processInfo.processIdentifier
        return NSRunningApplication.runningApplications(withBundleIdentifier: bid)
            .filter { $0.processIdentifier != mine && !$0.isTerminated }
    }
}
