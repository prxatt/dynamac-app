import Foundation

extension Bundle {
    /// The marketing version string (CFBundleShortVersionString).
    var releaseVersionNumber: String? {
        infoDictionary?["CFBundleShortVersionString"] as? String
    }

    /// The build number (CFBundleVersion).
    var buildVersionNumber: String? {
        infoDictionary?["CFBundleVersion"] as? String
    }
}
