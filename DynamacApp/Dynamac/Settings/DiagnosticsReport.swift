import AppKit
import AVFoundation
import CoreLocation
import Defaults
import Foundation

/// A plain-text summary a person can paste into a support email. Nothing is sent anywhere: it is copied to the
/// clipboard only when asked, and it holds no titles, events, tasks, files, lyrics or agent text.
@MainActor
enum DiagnosticsReport {
    static func text() -> String {
        let info = Bundle.main
        let process = ProcessInfo.processInfo
        let screens = NSScreen.screens
        func state(_ granted: Bool) -> String { granted ? "allowed" : "not allowed" }
        let location = CLLocationManager().authorizationStatus
        let lines: [(String, String)] = [
            ("App", "\(DynamacBrand.name) \(info.releaseVersionNumber ?? "?") (\(info.buildVersionNumber ?? "?"))"),
            ("macOS", process.operatingSystemVersionString),
            ("Mac", "\(machine()), \(process.physicalMemory / 1_073_741_824) GB memory"),
            ("Displays", screens.map { "\(Int($0.frame.width))x\(Int($0.frame.height))\($0.safeAreaInsets.top > 0 ? " notch" : "")" }.joined(separator: ", ")),
            ("Calendar", state(CalendarService.hasFullAccess(to: .event))),
            ("Reminders", state(CalendarService.hasFullAccess(to: .reminder))),
            ("Camera", state(AVCaptureDevice.authorizationStatus(for: .video) == .authorized)),
            ("Location", state(location == .authorizedAlways || location == .authorized)),
            ("Accessibility", state(DynamacAccessibilityMonitor.shared.isTrusted)),
            ("Music source", String(describing: Defaults[.mediaController])),
            ("Glass style", Defaults[.dynamacGlassStyle].rawValue),
            ("Lyrics", Defaults[.enableLyrics] ? "on" : "off"),
            ("Weather", Defaults[.weatherEnabled] ? "on" : "off"),
            ("Lock screen", Defaults[.showOnLockScreen] ? "on" : "off"),
            ("Memory in use", memoryInUse()),
        ]
        return lines.map { "\($0.0): \($0.1)" }.joined(separator: "\n")
    }

    static func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text(), forType: .string)
    }

    private static func machine() -> String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var model = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("hw.model", &model, &size, nil, 0)
        let arch = ProcessInfo.processInfo.machineArchitecture
        return "\(String(cString: model)) \(arch)"
    }

    private static func memoryInUse() -> String {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? "\(info.phys_footprint / 1_048_576) MB" : "?"
    }
}

private extension ProcessInfo {
    var machineArchitecture: String {
        #if arch(arm64)
        return "Apple silicon"
        #else
        return "Intel"
        #endif
    }
}
