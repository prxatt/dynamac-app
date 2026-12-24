//
//  ScreenBrightnessBackend.swift
//  DynamacXPCHelper
//
//  Built-in display brightness. The private DisplayServices functions are tried
//  first; older or external setups fall back to the IOKit display-connect service
//  that matches the main display's vendor and product ids.
//

import CoreGraphics
import Foundation
import IOKit
import IOKit.graphics

final class ScreenBrightnessBackend {
    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightness = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private static let displayServicesPath =
        "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"

    private let displayServices: UnsafeMutableRawPointer? = dlopen(displayServicesPath, RTLD_LAZY)

    deinit {
        if let displayServices { dlclose(displayServices) }
    }

    var isAvailable: Bool {
        currentBrightness() != nil
    }

    func currentBrightness() -> Float? {
        let display = CGMainDisplayID()
        if let value = displayServicesBrightness(of: display) { return value }
        return ioKitBrightness(of: display)
    }

    func setBrightness(_ value: Float) -> Bool {
        let clamped = min(max(value, 0), 1)
        let display = CGMainDisplayID()
        if setDisplayServicesBrightness(clamped, of: display) { return true }
        return setIOKitBrightness(clamped, of: display)
    }

    // MARK: - DisplayServices

    private func displayServicesBrightness(of display: CGDirectDisplayID) -> Float? {
        guard let displayServices, let symbol = dlsym(displayServices, "DisplayServicesGetBrightness") else {
            return nil
        }
        let read = unsafeBitCast(symbol, to: GetBrightness.self)
        var value: Float = 0
        return read(display, &value) == 0 ? value : nil
    }

    private func setDisplayServicesBrightness(_ value: Float, of display: CGDirectDisplayID) -> Bool {
        guard let displayServices, let symbol = dlsym(displayServices, "DisplayServicesSetBrightness") else {
            return false
        }
        let write = unsafeBitCast(symbol, to: SetBrightness.self)
        return write(display, value) == 0
    }

    // MARK: - IOKit fallback

    private func ioKitBrightness(of display: CGDirectDisplayID) -> Float? {
        var result: Float?
        withMatchingService(for: display) { service in
            var value: Float = 0
            if IODisplayGetFloatParameter(service, 0, kIODisplayBrightnessKey as CFString, &value) == kIOReturnSuccess {
                result = value
            }
        }
        return result
    }

    private func setIOKitBrightness(_ value: Float, of display: CGDirectDisplayID) -> Bool {
        var succeeded = false
        withMatchingService(for: display) { service in
            if IODisplaySetFloatParameter(service, 0, kIODisplayBrightnessKey as CFString, value) == kIOReturnSuccess {
                succeeded = true
            }
        }
        return succeeded
    }

    /// Calls `body` with the display-connect service whose vendor and product ids match.
    private func withMatchingService(for display: CGDirectDisplayID, _ body: (io_service_t) -> Void) {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(
            kIOMainPortDefault,
            IOServiceMatching("IODisplayConnect"),
            &iterator
        ) == KERN_SUCCESS else { return }
        defer { IOObjectRelease(iterator) }

        let vendor = CGDisplayVendorNumber(display)
        let product = CGDisplayModelNumber(display)

        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            guard let info = IODisplayCreateInfoDictionary(service, IOOptionBits(kIODisplayOnlyPreferredName))
                .takeRetainedValue() as? [String: Any] else { continue }
            let serviceVendor = (info[kDisplayVendorID] as? NSNumber)?.uint32Value
            let serviceProduct = (info[kDisplayProductID] as? NSNumber)?.uint32Value
            if serviceVendor == vendor, serviceProduct == product {
                body(service)
                return
            }
        }
    }
}
