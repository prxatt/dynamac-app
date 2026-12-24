//
//  NotchHoverMonitor.swift
//  Dynamac — disabled as a global open/close driver.
//
//  Global mouse polling compared open vs closed hit rects and flipped open/close
//  every few events (“audio reactive” glitch). Hover open/close is owned only by
//  ContentView’s onHover with latch + revalidation (stable).
//

import Foundation

@MainActor
final class NotchHoverMonitor {
    static let shared = NotchHoverMonitor()

    private init() {}

    /// No-op. Kept so call sites compile; do not re-enable global flap monitors.
    func attach(to viewModel: DynamacViewModel) {}

    func start() {}
    func stop() {}
}
