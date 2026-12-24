import Defaults
import SwiftUI

/// Back button and six capsules showing where the user is in optional setup.
struct OnboardingProgress: View {
    let step: Int
    let isBusy: Bool
    let onBack: (() -> Void)?
    @Default(.dynamacGlassStyle) private var style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            if let onBack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(SettingsInk.accent(for: style))
                .disabled(isBusy)
                .keyboardShortcut(.leftArrow, modifiers: [.command])
                .accessibilityLabel("Back")
                .help("Back")
            } else {
                Color.clear.frame(width: 24, height: 24)
            }
            HStack(spacing: 6) {
                ForEach(1...OnboardingStep.setupCount, id: \.self) { index in
                    Capsule()
                        .fill(index <= step ? SettingsInk.accent(for: style) : DynamacChrome.trackBackground(for: style))
                        .frame(width: index == step ? 26 : 8, height: 5)
                }
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: step)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Optional setup")
            .accessibilityValue("Step \(step) of \(OnboardingStep.setupCount)")
            Spacer(minLength: 0)
        }
    }
}
