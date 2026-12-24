import Defaults
import SwiftUI

/// "Make it your own." The end of the flow.
struct OnboardingFinishStep: View {
    let canGoBack: Bool
    let onBack: () -> Void
    let onOpenSettings: () -> Void
    let onFinish: () -> Void
    @Default(.dynamacGlassStyle) private var style

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                if canGoBack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold)).frame(width: 24, height: 24)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(SettingsInk.accent(for: style))
                    .keyboardShortcut(.leftArrow, modifiers: [.command])
                    .accessibilityLabel("Back")
                    .help("Back")
                } else {
                    Image("DynamacBrand").resizable().frame(width: 26, height: 26).accessibilityHidden(true)
                }
                Spacer()
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Make it your own.")
                    .font(.system(size: 28, weight: .semibold)).tracking(-0.6)
                    .accessibilityAddTraits(.isHeader)
                Text("Open DynaMac from the notch or menu bar.")
                    .font(.system(size: 14))
                    .foregroundStyle(DynamacChrome.secondaryLabel(for: style))
            }
            OnboardingNotchPreview(style: style)
                .frame(height: 112)
                .modifier(OnboardingArtworkMotion())
            VStack(alignment: .leading, spacing: 8) {
                ShortcutReferenceRow(keys: "⌘1", action: "Now Playing")
                ShortcutReferenceRow(keys: "⌘2", action: "Intent")
                ShortcutReferenceRow(keys: "⌘3", action: "Shelf")
                ShortcutReferenceRow(keys: "⌘N", action: "New task or event")
            }
            Text("If you connected agents, reopen those apps so they pick up LIVE status.")
                .font(.system(size: 12))
                .foregroundStyle(DynamacChrome.secondaryLabel(for: style))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack {
                Button("Settings", action: onOpenSettings)
                    .buttonStyle(.borderless).tint(.primary)
                Spacer()
                Button("Open DynaMac", action: onFinish)
                    .buttonStyle(.borderedProminent)
                    .tint(DynamacPalette.cobalt)
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
