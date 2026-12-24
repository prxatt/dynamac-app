import SwiftUI

/// Shared motion for the open notch. Short and ease-out: these actions happen many times a day, so the
/// motion should confirm the change, never make the user wait for it.
enum DynamacMotion {
    /// Strong ease-out (cubic-bezier .23, 1, .32, 1).
    static func easeOut(_ duration: Double) -> Animation { .timingCurve(0.23, 1, 0.32, 1, duration: duration) }

    /// The open panel's content: it trails the shape slightly, then settles. It leaves faster than it arrives.
    static func panelReveal(reduceMotion: Bool) -> AnyTransition {
        if reduceMotion { return .opacity.animation(easeOut(0.12)) }
        return .asymmetric(
            insertion: .scale(scale: 0.96, anchor: .top).combined(with: .opacity).animation(easeOut(0.26).delay(0.05)),
            removal: .opacity.animation(easeOut(0.1)))
    }

    /// Tab content: the new tab slides a few points in from the side it sits on, the old one just fades.
    static func tabContent(direction: Int, reduceMotion: Bool) -> AnyTransition {
        if reduceMotion { return .opacity.animation(easeOut(0.12)) }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: CGFloat(direction) * 14)).animation(easeOut(0.2)),
            removal: .opacity.animation(easeOut(0.09)))
    }
}

/// Press feedback for small chrome buttons: a quick, subtle dip.
struct DynamacPressStyle: ButtonStyle {
    var scale: CGFloat = 0.96
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .animation(DynamacMotion.easeOut(0.12), value: configuration.isPressed)
    }
}

/// Swaps tab content with a direction-aware cross-fade. Order follows the tab bar.
struct TabContentSwitcher<Content: View>: View {
    let current: NotchViews
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var previous: NotchViews

    init(current: NotchViews, @ViewBuilder content: @escaping () -> Content) {
        self.current = current
        self.content = content
        _previous = State(initialValue: current)
    }

    private static func rank(_ view: NotchViews) -> Int {
        switch view { case .home: 0; case .intent: 1; case .shelf: 2 }
    }

    var body: some View {
        // `previous` still holds the old tab while this body runs for the new one, which gives the direction.
        let direction = Self.rank(current) >= Self.rank(previous) ? 1 : -1
        ZStack(alignment: .top) {
            content()
                .id(current)
                .transition(DynamacMotion.tabContent(direction: direction, reduceMotion: reduceMotion))
        }
        .onChange(of: current) { _, new in previous = new }
    }
}
