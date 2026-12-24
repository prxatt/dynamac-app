//
//  HoverButton.swift
//  Dynamac — icon button with a soft capsule highlight on hover.
//

import SwiftUI

struct HoverButton: View {
    let icon: String
    var iconColor: Color = .primary
    var scale: Image.Scale = .medium
    let action: () -> Void
    var contentTransition: ContentTransition = .symbolEffect

    @State private var isHovering = false

    private var edge: CGFloat {
        switch scale {
        case .small: 22
        case .large: 30
        default: 26
        }
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .imageScale(scale)
                .foregroundStyle(iconColor)
                .contentTransition(contentTransition)
                .frame(width: edge, height: edge)
                .background(
                    Capsule().fill(isHovering ? Color.white.opacity(0.14) : .clear)
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) { isHovering = hovering }
        }
    }
}
