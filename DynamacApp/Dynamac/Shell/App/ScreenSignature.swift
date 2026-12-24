//
//  ScreenSignature.swift
//  Dynamac — a comparable snapshot of the connected displays.
//

import AppKit

/// Identity and geometry of one display, used to detect real layout changes.
struct ScreenSignature: Equatable {
    let uuid: String
    let frame: CGRect

    @MainActor
    static func current() -> [ScreenSignature] {
        NSScreen.screens
            .compactMap { screen in
                screen.displayUUID.map { ScreenSignature(uuid: $0, frame: screen.frame) }
            }
            .sorted { $0.uuid < $1.uuid }
    }
}
