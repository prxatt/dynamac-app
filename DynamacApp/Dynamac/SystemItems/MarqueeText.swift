import AppKit
import SwiftUI

private struct TextWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Single-line text that scrolls sideways when it does not fit its width.
struct MarqueeText: View {
    @Binding var text: String
    var font: Font
    var nsFont: NSFont.TextStyle
    var textColor: Color
    var backgroundColor: Color
    var minDuration: Double
    var frameWidth: CGFloat

    @State private var textWidth: CGFloat = 0
    @State private var offset: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let gap: CGFloat = 20
    private static let speed: CGFloat = 30

    init(
        _ text: Binding<String>,
        font: Font = .body,
        nsFont: NSFont.TextStyle = .body,
        textColor: Color = .primary,
        backgroundColor: Color = .clear,
        minDuration: Double = 3.0,
        frameWidth: CGFloat = 200
    ) {
        _text = text
        self.frameWidth = frameWidth
        self.minDuration = minDuration
        self.backgroundColor = backgroundColor
        self.textColor = textColor
        self.nsFont = nsFont
        self.font = font
    }

    private var lineHeight: CGFloat { NSFont.preferredFont(forTextStyle: nsFont).pointSize }
    private var overflows: Bool { textWidth > frameWidth }

    private var staticText: String {
        let budget = max(12, Int(frameWidth / max(1, lineHeight * 0.55)))
        return DynamacTextSanitize.truncateAtWordBoundary(text, maxChars: budget, ellipsis: true)
    }

    private var restartKey: String { "\(text)|\(Int(textWidth))|\(Int(frameWidth))|\(reduceMotion)" }

    var body: some View {
        ZStack(alignment: .leading) {
            if overflows && !reduceMotion {
                HStack(spacing: Self.gap) {
                    label(text)
                    label(text)
                }
                .offset(x: offset)
            } else {
                label(overflows ? staticText : text)
            }
        }
        .frame(width: frameWidth, alignment: .leading)
        .frame(height: lineHeight * 1.35)
        .background(backgroundColor)
        .clipped()
        .background(alignment: .leading) {
            // Hidden single-line copy used only to measure natural width.
            Text(text)
                .font(font)
                .lineLimit(1)
                .fixedSize()
                .background(GeometryReader { Color.clear.preference(key: TextWidthKey.self, value: $0.size.width) })
                .hidden()
        }
        .onPreferenceChange(TextWidthKey.self) { textWidth = $0 }
        .task(id: restartKey) { await scroll() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    private func label(_ string: String) -> some View {
        Text(string)
            .font(font)
            .foregroundStyle(textColor)
            .lineLimit(1)
            .fixedSize()
    }

    private func scroll() async {
        offset = 0
        guard overflows, !reduceMotion else { return }
        try? await Task.sleep(for: .seconds(minDuration))
        guard !Task.isCancelled else { return }
        let distance = textWidth + Self.gap
        withAnimation(.linear(duration: Double(distance / Self.speed)).repeatForever(autoreverses: false)) {
            offset = -distance
        }
    }
}
