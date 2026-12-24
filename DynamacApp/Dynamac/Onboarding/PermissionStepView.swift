import Defaults
import SwiftUI

/// One optional setup screen: art, copy, a privacy note and two buttons.
struct PermissionStepView: View {
    let model: OnboardingModel
    @ObservedObject private var access = DynamacAccessibilityMonitor.shared
    @Default(.dynamacGlassStyle) private var style

    private var copy: OnboardingCopy {
        OnboardingCopy.forStep(model.step, canRequestAccessibility: access.canRequestAccessibility)
            ?? OnboardingCopy(symbol: "sparkles", title: "", detail: "", privacyNote: "", tagline: "")
    }

    private var footnote: String? {
        if model.isReview { return "This is a tour. Nothing is requested or changed." }
        if model.step == .accessibilityPermission, !access.isTrusted, model.footnote == nil {
            return access.settingsHint
        }
        return model.footnote
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            OnboardingProgress(
                step: model.step.setupNumber ?? 1,
                isBusy: model.isBusy,
                onBack: model.flow.canGoBack ? { model.goBack() } : nil)
            PermissionArtwork(step: model.step, symbol: copy.symbol, tagline: copy.tagline)
            VStack(alignment: .leading, spacing: 10) {
                Text(copy.title)
                    .font(.system(size: 28, weight: .semibold)).tracking(-0.6)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(copy.detail)
                    .font(.system(size: 14))
                    .foregroundStyle(DynamacChrome.secondaryLabel(for: style))
                    .fixedSize(horizontal: false, vertical: true)
                Text("Optional. Change this later in Settings.")
                    .font(.system(size: 12))
                    .foregroundStyle(DynamacChrome.tertiaryLabel(for: style))
            }
            Label(copy.privacyNote, systemImage: "lock.shield")
                .font(.system(size: 12))
                .foregroundStyle(DynamacChrome.secondaryLabel(for: style))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let footnote {
                Text(footnote)
                    .font(.system(size: 11))
                    .foregroundStyle(DynamacChrome.secondaryLabel(for: style))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(footnote)
            }
            HStack {
                Button("Not now") { model.skipStep() }
                    .buttonStyle(.borderless).tint(.primary)
                    .disabled(model.isBusy)
                Spacer()
                Button(model.primaryTitle(accessTrusted: access.isTrusted, canRequestAccess: access.canRequestAccessibility)) {
                    Task { await model.performPrimary() }
                }
                .buttonStyle(.borderedProminent)
                .tint(DynamacPalette.cobalt)
                .keyboardShortcut(.defaultAction)
                .disabled(model.isBusy)
            }
            .controlSize(.large)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { model.refreshGrantState() }
    }
}
