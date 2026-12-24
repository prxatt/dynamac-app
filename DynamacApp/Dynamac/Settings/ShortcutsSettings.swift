import KeyboardShortcuts
import SwiftUI

struct ShortcutsSettings: View {
    var body: some View {
        SettingsPage {
            SettingsGroup(title: "Keyboard shortcuts") {
                row("Toggle sneak peek", detail: "Briefly shows the media title and artist under the notch.", name: .toggleSneakPeek)
                Divider()
                row("Open or close the notch", detail: "Works from anywhere on your Mac.", name: .toggleNotchOpen)
            }
        }
    }

    private func row(_ title: String, detail: String, name: KeyboardShortcuts.Name) -> some View {
        HStack(spacing: 16) {
            SettingsRowLabel(title: title, detail: detail).accessibilityHidden(true)
            Spacer(minLength: 16)
            KeyboardShortcuts.Recorder("", name: name)
                .accessibilityLabel(title)
        }
    }
}
