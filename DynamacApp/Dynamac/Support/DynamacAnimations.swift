import SwiftUI

/// The motion presets for the notch. Instances carry the current presentation style;
/// the statics are style independent.
final class DynamacAnimations: ObservableObject {
    @Published var notchStyle: Style = .notch

    static let interactive = Animation.interactiveSpring(response: 0.38, dampingFraction: 0.8, blendDuration: 0)
    /// Opening grows fast and settles with a trace of overshoot. Closing is critically damped: it never bounces.
    static let open = Animation.spring(response: 0.46, dampingFraction: 0.88)
    static let close = Animation.spring(response: 0.38, dampingFraction: 1.0)
    static let content = Animation.smooth(duration: 0.35)

    var animation: Animation { Self.interactive }

    var bouncyAnimation: Animation {
        switch notchStyle {
        case .notch:
            .bouncy(duration: 0.4)
        default:
            .timingCurve(0.16, 1, 0.3, 1, duration: 0.7)
        }
    }
}
