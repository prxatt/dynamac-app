import SwiftUI

/// Twelve small segments that fill as a quantity is used. Animatable, so a change slides instead of jumping.
struct SegmentedBar: Shape {
    var share: Double
    var segments = 12
    var animatableData: Double {
        get { share }
        set { share = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let gap: CGFloat = 2
        let width = (rect.width - gap * CGFloat(segments - 1)) / CGFloat(segments)
        let lit = min(1, max(0, share)) * Double(segments)
        for index in 0..<segments {
            let fill = min(1, max(0, lit - Double(index)))
            guard fill > 0 else { continue }
            path.addRoundedRect(in: CGRect(x: CGFloat(index) * (width + gap), y: 0, width: width * CGFloat(fill), height: rect.height),
                                cornerSize: CGSize(width: 1.2, height: 1.2))
        }
        return path
    }
}

struct LedgerMeter: View {
    let share: Double
    let color: Color
    var track: Color = .white.opacity(0.16)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .leading) {
            SegmentedBar(share: 1).fill(track)
            SegmentedBar(share: share).fill(color)
                .animation(reduceMotion ? nil : .smooth(duration: 0.6), value: share)
        }
        .frame(height: 5)
    }
}

/// Label, meter and value on one line: how much, of what, in plain numerals.
struct LedgerRow: View {
    let label: String
    let share: Double?
    let value: String
    var color: Color
    var ink: Color = .white
    var secondary: Color = .white.opacity(0.6)

    var body: some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: 10, weight: .semibold))
                .foregroundStyle(secondary).lineLimit(1).fixedSize().frame(width: 54, alignment: .leading)
            if let share { LedgerMeter(share: share, color: color, track: secondary.opacity(0.3)) } else { Spacer(minLength: 0) }
            Text(value).font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(ink).lineLimit(1)
                .minimumScaleFactor(0.8).frame(width: 76, alignment: .trailing)
        }
        .frame(height: 15)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }
}

/// A state you can tell from its shape, not only its color: arc turning, !, check, ring.
struct AgentStateGlyph: View {
    enum Kind { case working, needsYou, finished, ready, stale }
    let kind: Kind
    var size: CGFloat = 13
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var begin = Date()

    var body: some View {
        Group {
            switch kind {
            case .working:
                TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
                    let turn = reduceMotion ? 0 : timeline.date.timeIntervalSince(begin) * 260
                    ZStack {
                        Circle().stroke(Color(red: 0.4, green: 0.8, blue: 1).opacity(0.22), lineWidth: 1.6)
                        Circle().trim(from: 0, to: 0.28).stroke(Color(red: 0.4, green: 0.8, blue: 1), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                            .rotationEffect(.degrees(turn))
                    }
                }
            case .needsYou:
                Text("!").font(.system(size: size, weight: .heavy)).foregroundStyle(Color(red: 1, green: 0.87, blue: 0.44))
            case .finished:
                Image(systemName: "checkmark").font(.system(size: size - 3, weight: .bold)).foregroundStyle(Color(red: 0.55, green: 0.92, blue: 0.7))
            case .ready:
                Circle().stroke(.secondary.opacity(0.6), lineWidth: 1.4).padding(1.5)
            case .stale:
                Image(systemName: "minus").font(.system(size: size - 4, weight: .bold)).foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
