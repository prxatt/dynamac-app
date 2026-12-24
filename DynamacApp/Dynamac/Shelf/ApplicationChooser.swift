import AppKit
import UniformTypeIdentifiers

/// "Choose Application" panel with a Recommended / All filter and an "Always Open With" checkbox
/// (shown for familiarity; it does not change any system association).
@MainActor
final class ApplicationChooser: NSObject, NSOpenSavePanelDelegate {
    private let recommended: Set<URL>
    private let filterPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let alwaysCheckbox = NSButton(checkboxWithTitle: "Always Open With", target: nil, action: nil)

    init(recommended: Set<URL>) {
        self.recommended = Set(recommended.map { $0.standardizedFileURL })
        super.init()
    }

    func run() -> URL? {
        let panel = NSOpenPanel()
        panel.prompt = "Open"
        panel.title = "Choose Application"
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.delegate = self

        filterPopup.addItems(withTitles: ["Recommended Applications", "All Applications"])
        filterPopup.target = self
        filterPopup.action = #selector(filterChanged)
        let stack = NSStackView(views: [filterPopup, alwaysCheckbox])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
        panel.accessoryView = stack
        panel.isAccessoryViewDisclosed = true

        defer { ShelfWindowFocus.restore() }
        return panel.runModal() == .OK ? panel.url : nil
    }

    @objc private func filterChanged() {
        // The panel re-validates its rows when the selection or directory changes.
        NSApp.keyWindow?.makeFirstResponder(nil)
    }

    nonisolated func panel(_ sender: Any, shouldEnable url: URL) -> Bool {
        MainActor.assumeIsolated {
            guard filterPopup.indexOfSelectedItem == 0, url.pathExtension == "app" else { return true }
            return recommended.isEmpty || recommended.contains(url.standardizedFileURL)
        }
    }
}
