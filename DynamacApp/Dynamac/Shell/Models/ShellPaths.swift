//
//  ShellPaths.swift
//  Dynamac — small app-wide constants and locations.
//

import Foundation

let documentsDirectory: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

let bundleIdentifier: String = Bundle.main.bundleIdentifier ?? DynamacBrand.name

/// "<short version> (<build>)".
let appVersion: String = {
    let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
    return "\(short) (\(build))"
}()

/// The user's caches directory (named for its original role as scratch space).
let temporaryDirectory: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]

let spacing: CGFloat = 16
