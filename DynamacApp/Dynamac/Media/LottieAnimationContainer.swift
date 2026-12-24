import Defaults
import SwiftUI

/// The closed-notch visualizer the user added themselves. There is no hosted default: nothing is fetched
/// unless the user entered the animation's address.
struct LottieAnimationContainer: View {
    @Default(.selectedVisualizer) private var selectedVisualizer

    var body: some View {
        if let selectedVisualizer { animation(selectedVisualizer) }
    }

    private func animation(_ selectedVisualizer: CustomVisualizer) -> some View {
        LottieView(
            url: selectedVisualizer.url,
            speed: Double(selectedVisualizer.speed),
            loopMode: .loop
        )
        .accessibilityHidden(true)
    }
}
