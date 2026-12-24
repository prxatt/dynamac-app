import AppKit
import SwiftUI

/// Four small bars that dance while music plays and rest when it is paused.
struct AudioSpectrumView: NSViewRepresentable {
    @Binding var isPlaying: Bool

    func makeNSView(context: Context) -> SpectrumBarsView {
        let view = SpectrumBarsView()
        view.setPlaying(isPlaying)
        return view
    }

    func updateNSView(_ view: SpectrumBarsView, context: Context) {
        view.setPlaying(isPlaying)
    }

    static func dismantleNSView(_ view: SpectrumBarsView, coordinator: ()) {
        view.setPlaying(false)
    }
}

final class SpectrumBarsView: NSView {
    private static let barCount = 4
    private static let restScale: CGFloat = 0.35
    private static let barWidth: CGFloat = 2
    private static let tickInterval: TimeInterval = 0.3

    private var bars: [CALayer] = []
    private var timer: Timer?
    private var playing = false

    override var intrinsicContentSize: NSSize { NSSize(width: 16, height: 14) }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        for _ in 0..<Self.barCount {
            let bar = CALayer()
            bar.backgroundColor = NSColor.white.cgColor
            bar.cornerRadius = Self.barWidth / 2
            bar.anchorPoint = CGPoint(x: 0.5, y: 0)
            bar.transform = CATransform3DMakeScale(1, Self.restScale, 1)
            layer?.addSublayer(bar)
            bars.append(bar)
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layout() {
        super.layout()
        let gap = (bounds.width - Self.barWidth * CGFloat(Self.barCount)) / CGFloat(Self.barCount - 1)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, bar) in bars.enumerated() {
            bar.bounds = CGRect(x: 0, y: 0, width: Self.barWidth, height: bounds.height)
            bar.position = CGPoint(x: Self.barWidth / 2 + CGFloat(index) * (Self.barWidth + gap), y: 0)
        }
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // Never keep a timer alive for a view that is not on screen.
        if window == nil { stopTimer() } else if playing { startTimer() }
    }

    func setPlaying(_ value: Bool) {
        guard value != playing else { return }
        playing = value
        if value { startTimer() } else {
            stopTimer()
            animateBars(to: { _ in Self.restScale })
        }
    }

    private func startTimer() {
        guard timer == nil, window != nil else { return }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let timer = Timer(timeInterval: Self.tickInterval, repeats: true) { [weak self] _ in
            self?.animateBars(to: { _ in CGFloat.random(in: 0.35...1.0) })
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        animateBars(to: { _ in CGFloat.random(in: 0.35...1.0) })
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func animateBars(to scale: (Int) -> CGFloat) {
        for (index, bar) in bars.enumerated() {
            let target = scale(index)
            let from = bar.presentation()?.value(forKeyPath: "transform.scale.y") as? CGFloat ?? Self.restScale
            let animation = CABasicAnimation(keyPath: "transform.scale.y")
            animation.fromValue = from
            animation.toValue = target
            animation.duration = Self.tickInterval
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            animation.preferredFrameRateRange = CAFrameRateRange(minimum: 12, maximum: 24, preferred: 24)
            bar.transform = CATransform3DMakeScale(1, target, 1)
            bar.add(animation, forKey: "scale")
        }
    }
}
