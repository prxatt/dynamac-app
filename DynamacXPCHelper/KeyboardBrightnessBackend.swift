//
//  KeyboardBrightnessBackend.swift
//  DynamacXPCHelper
//
//  Keyboard backlight brightness through the private CoreBrightness framework,
//  loaded at runtime. If the framework or its client class cannot be loaded the
//  backend reports itself unavailable and every call fails softly.
//

import Foundation
import ObjectiveC

final class KeyboardBrightnessBackend {
    private static let frameworkPath = "/System/Library/PrivateFrameworks/CoreBrightness.framework"
    private static let keyboardID: UInt64 = 1

    private typealias GetBrightness = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias SetBrightness = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool
    private typealias QueryAvailability = @convention(c) (AnyObject, Selector, UInt64) -> Bool

    private let client: NSObject?

    init() {
        client = Self.makeClient()
    }

    var isAvailable: Bool {
        guard let client else { return false }
        for name in ["isBacklightAvailableOnKeyboard:", "isBacklightSupportedOnKeyboard:"] {
            let selector = Selector(name)
            if let query = implementation(of: selector, on: client, as: QueryAvailability.self) {
                return query(client, selector, Self.keyboardID)
            }
        }
        // No availability query on this OS: usable if brightness can at least be read.
        return implementation(of: Selector(("brightnessForKeyboard:")), on: client, as: GetBrightness.self) != nil
    }

    func currentBrightness() -> Float? {
        guard let client else { return nil }
        let selector = Selector(("brightnessForKeyboard:"))
        guard let read = implementation(of: selector, on: client, as: GetBrightness.self) else { return nil }
        return read(client, selector, Self.keyboardID)
    }

    func setBrightness(_ value: Float) -> Bool {
        guard let client else { return false }
        let selector = Selector(("setBrightness:forKeyboard:"))
        guard let write = implementation(of: selector, on: client, as: SetBrightness.self) else { return false }
        return write(client, selector, min(max(value, 0), 1), Self.keyboardID)
    }

    // MARK: - Runtime lookup

    private static func makeClient() -> NSObject? {
        guard let bundle = Bundle(path: frameworkPath), bundle.load(),
              let type = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else {
            return nil
        }
        return type.init()
    }

    private func implementation<T>(of selector: Selector, on object: NSObject, as type: T.Type) -> T? {
        guard let method = class_getInstanceMethod(object_getClass(object), selector) else { return nil }
        return unsafeBitCast(method_getImplementation(method), to: type)
    }
}
