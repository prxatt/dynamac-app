//
//  IntentPanelFrame.swift
//

import SwiftUI

struct IntentPanelFrame<Content: View>: View {
    enum Variant { case today, calendar }

    let variant: Variant
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .modifier(IntentColoredSurface(fill: variant == .today ? IntentPalette.todayFill : IntentPalette.calendarFill))
    }
}

/// A restrained glass edge shared by agenda, creation and focus surfaces.
struct IntentColoredSurface: ViewModifier {
    let fill: Color
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        content
            .background(fill, in: shape)
            .overlay {
                if !reduceTransparency {
                    shape.fill(LinearGradient(stops: [
                        .init(color: .white.opacity(0.10), location: 0),
                        .init(color: .clear, location: 0.45),
                        .init(color: .black.opacity(0.04), location: 1)
                    ], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .allowsHitTesting(false)
                }
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.40), .white.opacity(0.08)],
                    startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.7)
                    .allowsHitTesting(false)
            }
            .clipShape(shape)
    }
}
