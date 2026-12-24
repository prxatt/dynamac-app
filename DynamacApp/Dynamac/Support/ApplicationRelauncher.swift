import AppKit

enum ApplicationRelauncher {
    /// Starts a detached shell that reopens this app shortly after it quits, then quits.
    @MainActor
    static func restart() {
        let quoted = Bundle.main.bundlePath.replacingOccurrences(of: "'", with: "'\\''")
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = ["-c", "sleep 0.4; open '\(quoted)'"]
        try? helper.run()
        NSApp.terminate(nil)
    }
}
