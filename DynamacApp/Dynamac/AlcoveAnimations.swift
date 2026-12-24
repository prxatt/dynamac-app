//
//  AlcoveAnimations.swift
//  AlcoveAnimations.swift
//  Dynamac — spring presets for notch surfaces.
//

import SwiftUI

enum AlcoveSpring {
    /// Notch/card expansion spring.
    case cardOpen
    /// Notch/card collapse spring.
    case cardClose
    /// Status indicator pulses (training dot, live activity accents).
    case hudPulse
    /// Drop-down sheets (Local AI panel) — snappy with gentle overshoot.
    case sheetDrop
    /// Tab capsule glide.
    case tabSwitch
}

enum AlcoveAnimations {
    static func animation(for spring: AlcoveSpring) -> Animation {
        switch spring {
        case .cardOpen:
            return DynamacAnimations.open
        case .cardClose:
            return DynamacAnimations.close
        case .hudPulse:
            return .spring(response: 0.6, dampingFraction: 0.55, blendDuration: 0)
        case .sheetDrop:
            return .spring(response: 0.3, dampingFraction: 0.78, blendDuration: 0)
        case .tabSwitch:
            return .spring(response: 0.32, dampingFraction: 0.85, blendDuration: 0)
        }
    }
}

extension View {
    /// Applies an Alcove preset that re-triggers whenever `value` changes.
    func alcoveAnimated<V: Equatable>(_ spring: AlcoveSpring, value: V) -> some View {
        animation(AlcoveAnimations.animation(for: spring), value: value)
    }
}
