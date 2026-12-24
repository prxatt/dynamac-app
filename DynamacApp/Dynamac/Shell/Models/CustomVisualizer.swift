//
//  CustomVisualizer.swift
//  Dynamac — a user-added Lottie animation for the closed-notch visualizer.
//

import CoreGraphics
import Defaults
import Foundation

struct CustomVisualizer: Codable, Hashable, Identifiable, Defaults.Serializable {
    /// Persisted under this exact property name; do not rename.
    var UUID: Foundation.UUID
    var name: String
    var url: URL
    var speed: CGFloat = 1.0

    var id: Foundation.UUID { UUID }

    private enum CodingKeys: String, CodingKey {
        case UUID, name, url, speed
    }
}
