//
//  DynamacNotchApp.swift
//  Dynamac — app entry point: the menu-bar item and the command menu.
//
//  Dynamac is a menu-bar agent. All notch windows are owned by `AppDelegate`.
//

import AppKit
import Defaults
import Sparkle
import SwiftUI

@main
struct DynamacNotchApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Default(.menubarIcon) var showMenuBarIcon

    /// Constructed without starting: no appcast is contacted until Dynamac has its own.
    private let updaterController: SPUStandardUpdaterController

    init() {
        updaterController = SPUStandardUpdaterController(
            startingUpdater: false,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
        SettingsWindowController.shared.setUpdaterController(updaterController)
    }

    @SceneBuilder var body: some Scene {
        MenuBarExtra(isInserted: $showMenuBarIcon) {
            menuItems
        } label: {
            MenuBarIconLabel()
        }
        .menuBarExtraStyle(.menu)
        .commands { appCommands }
    }

    private static func openSettings() {
        DispatchQueue.main.async { SettingsWindowController.shared.showWindow() }
    }

    private static func post(_ name: Notification.Name) {
        NotificationCenter.default.post(name: name, object: nil)
    }

    @ViewBuilder private var menuItems: some View {
        Button("Open DynaMac Settings") { Self.openSettings() }
            .keyboardShortcut(",", modifiers: .command)
        Button("Open Notch Bubble") { Self.post(.dynamacPresentNotch) }
            .keyboardShortcut("n", modifiers: [.command, .shift])

        Divider()
        Text("by \(DynamacBrand.company)")
            .font(.caption)
        Divider()

        Button("Welcome tour") { Self.post(.dynamacReviewWelcome) }
        Button("Restart DynaMac") { ApplicationRelauncher.restart() }
        Button("Quit DynaMac", role: .destructive) { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q", modifiers: .command)
    }

    private var appCommands: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Welcome tour") { Self.post(.dynamacReviewWelcome) }
            Button("Open DynaMac") { Self.post(.dynamacPresentNotch) }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Button("DynaMac Settings…") { Self.openSettings() }
                .keyboardShortcut(",", modifiers: .command)
        }
    }
}
