//
//  AgentAXContext.swift
//  Read agent window / file titles via Accessibility (no screen capture).
//

import AppKit
import Foundation

struct AgentAXSnapshot: Equatable {
    var windowTitle: String
    var documentHint: String
    var accessibilityTrusted: Bool
    /// Raw AX strings (incl. web-area status) for live-state detection.
    var scanLabels: [String] = []

    var bestLabel: String {
        if !documentHint.isEmpty { return documentHint }
        if !windowTitle.isEmpty { return windowTitle }
        return ""
    }
}

enum AgentAXContext {
    static func requestAccess() { Task { @MainActor in DynamacAccessibilityMonitor.shared.requestAccess() } }
    static func openSettingsPane() { Task { @MainActor in _ = DynamacAccessibilityMonitor.shared.openSettings() } }
    static func activate(_ app: NSRunningApplication) {
        // Never hide Dynamac itself: hiding the app hides the notch panel, and it would stay gone.
        // `activate` is ignored for an app that is not frontmost, and Dynamac never is; opening the app works.
        if let url = app.bundleURL {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        } else {
            _ = app.activate(options: [.activateAllWindows])
        }
    }
}
