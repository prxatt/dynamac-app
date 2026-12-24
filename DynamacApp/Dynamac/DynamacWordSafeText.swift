//
//  DynamacWordSafeText.swift
//  Single-line labels that truncate at word boundaries — never mid-word.
//

import SwiftUI

/// Static label: word-safe tail truncation inside a fixed width.
struct WordSafeText: View {
    let text: String
    var font: Font = .body
    var color: Color = .primary
    var maxWidth: CGFloat
    var maxChars: Int = 80

    private var display: String {
        DynamacTextSanitize.truncateAtWordBoundary(text, maxChars: maxChars, ellipsis: true)
    }

    var body: some View {
        Text(display)
            .font(font)
            .foregroundStyle(color)
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: maxWidth, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Marquee when overflow; word-safe static line when it fits.
struct WordSafeMarquee: View {
    let text: String
    var font: Font = .body
    var nsFont: NSFont.TextStyle = .caption1
    var color: Color = .primary
    var frameWidth: CGFloat
    var minDuration: Double = 0.35

    var body: some View {
        MarqueeText(
            .constant(text),
            font: font,
            nsFont: nsFont,
            textColor: color,
            minDuration: minDuration,
            frameWidth: frameWidth
        )
    }
}
