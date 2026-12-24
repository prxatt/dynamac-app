//
//  DynamacBrand.swift
//  Dynamac by Surface Tension
//

import Foundation
import AppKit

enum DynamacBrand {
    /// Dedicated Threefold asset, independent of Launch Services icon caches.
    static var icon: NSImage { NSImage(named: "DynamacBrand") ?? NSImage(systemSymbolName: "square.stack.3d.up", accessibilityDescription: "DynaMac")! }

    static let company = "Surface Tension"
    static let name = "Dynamac"
    static let tagline = "Mac notch HUD"

    static let productLine = "\(name) · \(tagline)"

    /// Keep in sync with the website in this repository.
    static let shortDescription =
        "Music, your day, and your agents without leaving the notch."

    static let releaseName = "Launch edition"
    static let marketingVersion = "1.0"
    static let buildNumber = "44"
    static let copyright = "© Surface Tension"
    /// Quiet maker credit shown in onboarding and Settings. Final wording is not locked.
    static let makerLine = "A Surface Tension product"
    /// Name of an image asset for the approved Surface Tension mark. Nil until the logo is locked.
    static let makerLogoAsset: String? = nil

    static let credits =
        "Dynamac by Surface Tension — Now Playing · Intent · Shelf."

    static let welcomeTagline = tagline
    /// The product's home. Connect the domain before shipping a build.
    static let websiteURL: URL? = URL(string: "https://dynamac.app")
    /// A public download is added only after Developer ID signing and notarization.
    static let downloadURL: URL? = nil
    /// No payment destination is enabled until verified by the creator.
    static let tipURL: URL? = nil
    static let repositoryURL: URL? = URL(string: "https://github.com/prxatt/dynamac-app")
    /// Where "Report an issue" goes. Security reports follow SECURITY.md instead.
    static let supportURL: URL? = URL(string: "https://github.com/prxatt/dynamac-app/issues")

    static let licenseLine = DynamacLicense.summary
    static let pricingLine = "Free. No payment, no account."
    static let tipLine = "Every update stays free."
}
