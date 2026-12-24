//
//  MusicSliderView.swift
//  Dynamac — playback position slider with elapsed and total time.
//

import AppKit
import Defaults
import SwiftUI

/// The timing values a playback slider needs to extrapolate the position between player updates.
struct PlaybackClock: Equatable {
    /// The instant being rendered.
    var now: Date
    /// When the player last reported `elapsed`.
    var reportedAt: Date
    /// Seconds into the track at `reportedAt`.
    var elapsed: Double
    var rate: Double
    var isPlaying: Bool

    /// Position at `now`, advanced from the last report only while playing.
    var extrapolated: Double {
        guard isPlaying else { return elapsed }
        return elapsed + max(0, now.timeIntervalSince(reportedAt)) * rate
    }

    func position(clampedTo duration: Double) -> Double {
        min(max(extrapolated, 0), duration)
    }

    static func current(of manager: MusicManager, at date: Date) -> PlaybackClock {
        PlaybackClock(
            now: date,
            reportedAt: manager.timestampDate,
            elapsed: manager.elapsedTime,
            rate: manager.playbackRate,
            isPlaying: manager.isPlaying
        )
    }
}

struct MusicSliderView: View {
    @Binding var sliderValue: Double
    @Binding var duration: Double
    @Binding var lastDragged: Date
    var color: NSColor
    @Binding var dragging: Bool

    /// Timing snapshot the position is extrapolated from between player updates.
    let clock: PlaybackClock
    /// Over a picture the times are plain white, never tinted by the cover (red on red is unreadable).
    var labelColor: Color? = nil

    /// Called once on release with the position to seek to.
    var onValueChange: (Double) -> Void

    @Default(.dynamacGlassStyle) private var glassStyle

    /// Updates arriving this soon after a drag are ignored, so the thumb doesn't jump back.
    private static let settleInterval: TimeInterval = 1

    private var hasTiming: Bool { duration.isFinite && duration > 0 }

    private var fillColor: Color {
        switch Defaults[.sliderColor] {
        case .albumArt:
            let base = Color(nsColor: color)
            return glassStyle == .liquidLight
                ? base.ensureMinimumBrightness(factor: 0.28)
                : base.ensureMinimumBrightness(factor: 0.82)
        case .accent:
            return .effectiveAccent
        case .white:
            return DynamacChrome.trackFill(for: glassStyle)
        }
    }

    private var timeColor: Color {
        if let labelColor { return labelColor }
        if Defaults[.playerColorTinting] {
            let base = Color(nsColor: color)
            return glassStyle == .liquidLight
                ? base.ensureMinimumBrightness(factor: 0.35)
                : base.ensureMinimumBrightness(factor: 0.72)
        }
        return DynamacChrome.secondaryLabel(for: glassStyle)
    }

    private var sliderRange: ClosedRange<Double> {
        hasTiming ? 0...duration : 0...1
    }

    private var track: some View {
        CustomSlider(
            value: $sliderValue,
            range: sliderRange,
            color: fillColor,
            trackBackground: DynamacChrome.trackBackground(for: glassStyle),
            dragging: $dragging,
            lastDragged: $lastDragged,
            onValueChange: { onValueChange($0) }
        )
            .frame(height: 10)
            .disabled(!hasTiming)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Playback position")
            .accessibilityValue(
                hasTiming
                    ? "\(Self.timeString(from: sliderValue)) of \(Self.timeString(from: duration))"
                    : "Timing unavailable"
            )
            .accessibilityAdjustableAction { direction in
                guard hasTiming else { return }
                let step = direction == .increment ? 5.0 : -5.0
                sliderValue = min(duration, max(0, sliderValue + step))
                lastDragged = Date()
                onValueChange(sliderValue)
            }
    }

    private var timeLabels: some View {
        HStack {
            Text(hasTiming ? Self.timeString(from: sliderValue) : "—")
            Spacer(minLength: 4)
            Text(hasTiming ? Self.timeString(from: duration) : "—")
        }
        .font(.system(size: 11, weight: .medium, design: .rounded))
        .monospacedDigit()
        .foregroundStyle(timeColor)
        .accessibilityHidden(true)
    }

    var body: some View {
        VStack(spacing: 3) {
            track
            timeLabels
        }
        .onAppear { syncPosition() }
        .onChange(of: clock.now) { syncPosition() }
        .onChange(of: clock.elapsed) { syncPosition() }
        .onChange(of: duration) { syncPosition() }
        .onChange(of: clock.isPlaying) { syncPosition() }
    }

    private func syncPosition() {
        guard !dragging, Date().timeIntervalSince(lastDragged) > Self.settleInterval else { return }
        sliderValue = hasTiming ? clock.position(clampedTo: duration) : 0
    }

    /// m:ss, or h:mm:ss from an hour up; an em dash for anything unusable.
    static func timeString(from seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < Double(Int32.max) else { return "—" }
        let total = Int(seconds)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let remainder = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, remainder)
        }
        return String(format: "%d:%02d", minutes, remainder)
    }
}
