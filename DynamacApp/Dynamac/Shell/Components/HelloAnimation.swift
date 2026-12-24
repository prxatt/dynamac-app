//
//  HelloAnimation.swift
//  Dynamac — the first-launch "hello" that draws itself inside the open notch.
//

import SwiftUI

struct HelloAnimation: View {
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0

    private static let startDelay: Duration = .milliseconds(600)
    private static let drawDuration = 4.0

    private static let gradient = LinearGradient(
        colors: [.blue, .purple, .red, .mint, .indigo, .pink],
        startPoint: .leading,
        endPoint: .trailing
    )

    var body: some View {
        ZStack {
            // Soft glow behind the stroke.
            HelloScriptShape()
                .trim(from: 0, to: progress)
                .stroke(Self.gradient, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
                .blur(radius: 8)

            HelloScriptShape()
                .trim(from: 0, to: progress)
                .stroke(Self.gradient, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
        }
        .aspectRatio(2.5, contentMode: .fit)
        .padding(.horizontal, 24)
        .accessibilityElement()
        .accessibilityLabel("Hello")
        .task {
            try? await Task.sleep(for: Self.startDelay)
            guard !Task.isCancelled else { return }
            if reduceMotion {
                progress = 1
                try? await Task.sleep(for: .seconds(1))
            } else {
                withAnimation(.easeInOut(duration: Self.drawDuration)) { progress = 1 }
                try? await Task.sleep(for: .seconds(Self.drawDuration))
            }
            guard !Task.isCancelled else { return }
            onFinish()
        }
    }
}
