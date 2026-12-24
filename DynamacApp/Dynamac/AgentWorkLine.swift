//
//  AgentWorkLine.swift
//  Truncated agent work label — expands in place on hover when layout clips.
//

import SwiftUI

struct AgentWorkLine: View {
    let text: String
    let maxWidth: CGFloat
    var lineLimit: Int = 2
    var font: Font = .system(size: 10, weight: .medium, design: .rounded)
    var color: Color = .primary

    @State private var hovering = false
    @State private var isTruncated = false
    @State private var limitedHeight: CGFloat = 0
    @State private var fullHeight: CGFloat = 0
    @State private var measureToken = 0

    var body: some View {
        Text(text)
            .font(font)
            .foregroundStyle(color)
            .lineLimit((hovering && isTruncated) ? nil : lineLimit)
            .truncationMode(.tail)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: maxWidth, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: true)
            .background(alignment: .topLeading) {
                truncationMeasurer
                    .id(measureToken)
            }
            .animation(.easeOut(duration: 0.14), value: hovering)
            .onHover { hovering = isTruncated ? $0 : false }
            .onPreferenceChange(LimitedHeightKey.self) { limitedHeight = $0; refreshTruncation() }
            .onPreferenceChange(FullHeightKey.self) { fullHeight = $0; refreshTruncation() }
            .onChange(of: text) { _ in remeasure() }
            .onChange(of: maxWidth) { _ in remeasure() }
            .onChange(of: lineLimit) { _ in remeasure() }
            .accessibilityLabel(text)
    }

    private var truncationMeasurer: some View {
        ZStack(alignment: .topLeading) {
            Text(text)
                .font(font)
                .lineLimit(lineLimit)
                .truncationMode(.tail)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: maxWidth, alignment: .topLeading)
                .fixedSize(horizontal: false, vertical: true)
                .background {
                    GeometryReader { geo in
                        Color.clear.preference(key: LimitedHeightKey.self, value: geo.size.height)
                    }
                }

            Text(text)
                .font(font)
                .lineLimit(nil)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: maxWidth, alignment: .topLeading)
                .fixedSize(horizontal: false, vertical: true)
                .background {
                    GeometryReader { geo in
                        Color.clear.preference(key: FullHeightKey.self, value: geo.size.height)
                    }
                }
        }
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func refreshTruncation() {
        guard limitedHeight > 0, fullHeight > 0 else { return }
        let clipped = fullHeight > limitedHeight + 0.5
        if isTruncated != clipped {
            isTruncated = clipped
            if !clipped { hovering = false }
        }
    }

    private func remeasure() {
        hovering = false
        measureToken += 1
    }
}

private struct LimitedHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct FullHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
