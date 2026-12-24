import Defaults
import SwiftUI

/// The welcome flow. The host window owns finishing, so every exit goes through the two closures.
struct OnboardingView: View {
    let onFinish: () -> Void
    let onOpenSettings: () -> Void
    @State private var model: OnboardingModel
    @Default(.dynamacGlassStyle) private var style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        step: OnboardingStep = .welcome,
        isReview: Bool = false,
        onFinish: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        self.onFinish = onFinish
        self.onOpenSettings = onOpenSettings
        _model = State(initialValue: OnboardingModel(step: step, isReview: isReview))
    }

    var body: some View {
        screen
            .id(model.step)
            .transition(.opacity)
            .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: model.step)
            .frame(width: 400, height: 600)
            .background { DynamacGlassBackground(style: style, cornerRadius: 20).ignoresSafeArea() }
            .ignoresSafeArea()
            .tint(DynamacPalette.cobalt)
            .preferredColorScheme(DynamacGlass.preferredScheme(for: style))
    }

    @ViewBuilder private var screen: some View {
        switch model.step {
        case .welcome, .intentIntroduction, .shelfIntroduction, .extrasIntroduction:
            OnboardingExperience(
                feature: feature(for: model.step),
                onNext: { model.next() },
                onSkip: onFinish,
                onBack: model.flow.canGoBack ? { model.goBack() } : nil)
        case .musicPermission:
            MusicChoiceStep(model: model)
        case .finished:
            OnboardingFinishStep(
                canGoBack: model.flow.canGoBack,
                onBack: { model.goBack() },
                onOpenSettings: onOpenSettings,
                onFinish: onFinish)
        default:
            PermissionStepView(model: model)
        }
    }

    private func feature(for step: OnboardingStep) -> OnboardingFeature {
        switch step {
        case .intentIntroduction: return .intent
        case .shelfIntroduction: return .shelf
        case .extrasIntroduction: return .extras
        default: return .playing
        }
    }
}
