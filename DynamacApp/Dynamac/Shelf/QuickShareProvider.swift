import Foundation

/// A destination for Quick Share. `id` doubles as the display name and as the stored preference.
struct QuickShareProvider: Identifiable, Hashable, Sendable {
    var id: String
    /// Small PNG of the service icon, when the system supplies one.
    var imageData: Data?
    var supportsRawText: Bool

    init(id: String, imageData: Data? = nil, supportsRawText: Bool = false) {
        self.id = id
        self.imageData = imageData
        self.supportsRawText = supportsRawText
    }

    static let airDropID = "AirDrop"
    static let systemShareMenuID = "System Share Menu"

    static let airDrop = QuickShareProvider(id: airDropID)
    /// Means "show the system share picker"; always listed last.
    static let systemShareMenu = QuickShareProvider(id: systemShareMenuID, supportsRawText: true)
    static let defaultProvider = airDrop

    var isAirDrop: Bool { id == Self.airDropID }
    var isSystemShareMenu: Bool { id == Self.systemShareMenuID }
}
