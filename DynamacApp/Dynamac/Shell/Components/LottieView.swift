//
//  LottieView.swift
//  Dynamac — SwiftUI wrapper that plays a remote Lottie animation.
//

import AppKit
import Lottie
import SwiftUI

struct LottieView: NSViewRepresentable {
    let url: URL
    let speed: Double
    let loopMode: LottieLoopMode

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> LottieAnimationView {
        let view = LottieAnimationView()
        view.contentMode = .scaleAspectFit
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .vertical)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return view
    }

    func updateNSView(_ view: LottieAnimationView, context: Context) {
        let coordinator = context.coordinator
        if coordinator.loadedURL != url {
            coordinator.loadedURL = url
            coordinator.loadTask?.cancel()
            coordinator.loadTask = Task { @MainActor [url, loopMode, speed, weak view] in
                let animation = await LottieAnimation.loadedFrom(url: url)
                guard !Task.isCancelled, let view, let animation else { return }
                view.animation = animation
                view.loopMode = loopMode
                view.animationSpeed = speed
                view.play()
            }
        } else {
            view.loopMode = loopMode
            view.animationSpeed = speed
        }
    }

    static func dismantleNSView(_ view: LottieAnimationView, coordinator: Coordinator) {
        coordinator.loadTask?.cancel()
        view.stop()
    }

    final class Coordinator {
        var loadedURL: URL?
        var loadTask: Task<Void, Never>?
    }
}
