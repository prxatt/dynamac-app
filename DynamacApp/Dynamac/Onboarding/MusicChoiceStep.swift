import Defaults
import SwiftUI

/// "Choose your music." The last optional screen, and where a Mac without Now Playing support starts.
struct MusicChoiceStep: View {
    @Bindable var model: OnboardingModel
    @Default(.dynamacGlassStyle) private var style

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            OnboardingProgress(
                step: model.step.setupNumber ?? OnboardingStep.setupCount,
                isBusy: model.isBusy,
                onBack: model.flow.canGoBack ? { model.goBack() } : nil)
            VStack(alignment: .leading, spacing: 8) {
                Text("Choose your music.")
                    .font(.system(size: 28, weight: .semibold)).tracking(-0.6)
                    .accessibilityAddTraits(.isHeader)
                Text("Pick where DynaMac listens. You can change this any time in Settings.")
                    .font(.system(size: 14))
                    .foregroundStyle(DynamacChrome.secondaryLabel(for: style))
                    .fixedSize(horizontal: false, vertical: true)
            }
            // Scrolls only when the list is taller than the space it has.
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(model.musicChoices) { choice in
                        MusicOptionCard(choice: choice, isSelected: model.musicSelection == choice) {
                            model.musicSelection = choice
                        }
                    }
                    if model.musicSelection == .youtubeMusic, let url = URL(string: "https://github.com/pear-devs/pear-desktop") {
                        Link("Get Pear Desktop", destination: url)
                            .font(.system(size: 12, weight: .medium))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(model.musicChoices.count > 4 ? .automatic : .hidden)
            if model.isReview {
                Text("This is a tour. Your choice is not saved.")
                    .font(.system(size: 11))
                    .foregroundStyle(DynamacChrome.secondaryLabel(for: style))
            }
            HStack {
                Spacer()
                Button(model.isReview ? "Next" : "Continue") {
                    Task { await model.performPrimary() }
                }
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
