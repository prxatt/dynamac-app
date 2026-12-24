import Foundation
import Security

/// Pin the main-app identity to this helper's signing requirement. Forks must update the app identifier.
enum HelperConnectionSecurity {
    static func configure(_ connection: NSXPCConnection) -> Bool {
        guard connection.effectiveUserIdentifier == geteuid(),
              let ownID = Bundle.main.bundleIdentifier else { return false }
        var code: SecCode?
        var staticCode: SecStaticCode?
        var requirement: SecRequirement?
        var text: CFString?
        var info: CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode,
              SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let signing = info as? [String: Any],
              let certs = signing[kSecCodeInfoCertificates as String] as? [Any], !certs.isEmpty,
              SecCodeCopyDesignatedRequirement(staticCode, [], &requirement) == errSecSuccess, let requirement,
              SecRequirementCopyString(requirement, [], &text) == errSecSuccess, let text else { return false }
        let ownClause = "identifier \"\(ownID)\""
        let ownRequirement = text as String
        guard ownRequirement.contains(ownClause) else { return false }
        let peerRequirement = ownRequirement.replacingOccurrences(of: ownClause, with: "identifier \"com.dynamac.app\"")
        connection.setCodeSigningRequirement(peerRequirement)
        return true
    }
}
