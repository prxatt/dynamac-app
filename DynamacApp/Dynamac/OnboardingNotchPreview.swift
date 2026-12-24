import SwiftUI
import Defaults

/// Miniature of the Intent tab inside a notch, used by Settings and onboarding.
struct OnboardingNotchPreview: View {
    let style: DynamacGlassStyle
    var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var epoch = Date()

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                ForEach(["Now Playing", "Intent", "Shelf"], id: \.self) { name in
                    if compact {
                        Capsule().fill(name == "Intent" ? DynamacPalette.cobalt : DynamacChrome.secondaryLabel(for: style).opacity(0.35))
                            .frame(width: 16, height: 5)
                    } else {
                        Text(name).font(.system(size: 10, weight: .semibold)).lineLimit(1)
                            .foregroundStyle(name == "Intent" ? Color.white : DynamacChrome.primaryLabel(for: style))
                            .padding(.horizontal, 6).padding(.vertical, 4)
                            .background(name == "Intent" ? DynamacPalette.cobalt : Color.clear, in: Capsule())
                    }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 6) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Date.now.formatted(.dateTime.day())).font(.system(size: compact ? 18 : 29, weight: .bold)).monospacedDigit()
                        Text("Today").font(.system(size: 10, weight: .semibold))
                    }
                    if !compact {
                    Rectangle().fill(IntentPalette.ink.opacity(0.16)).frame(width: 0.5)
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Calendar", systemImage: "calendar")
                        Label("To-dos", systemImage: "checklist")
                    }.font(.system(size: 10, weight: .medium)).padding(.top, 6)
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(IntentPalette.ink).padding(compact ? 6 : 9)
                .modifier(IntentColoredSurface(fill: DynamacPalette.persimmon))
                TimelineView(.animation(minimumInterval: 0.1, paused: compact || reduceMotion || !visible)) { timeline in
                    HStack(spacing: 8) {
                        if !compact {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Focus").font(.system(size: 10, weight: .semibold))
                                Text("25 min").font(.system(size: 18, weight: .bold)).monospacedDigit().lineLimit(1)
                            }.foregroundStyle(.white)
                        }
                        Spacer(minLength: 0)
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(compact ? 3 : 6), spacing: compact ? 1 : 2), count: 5), spacing: compact ? 1 : 2) {
                            ForEach(0..<25) { index in
                                let breath = compact || reduceMotion ? 0.5 : (1 - cos(timeline.date.timeIntervalSince(epoch) * .pi / 6)) / 2
                                let contour = (1 + cos(Double(index / 5 + index % 5) * 0.7 - breath)) / 2
                                RoundedRectangle(cornerRadius: 1)
                                    .fill(DynamacPalette.sunshine.opacity(0.15 + 0.85 * contour * (0.4 + 0.6 * breath)))
                                    .frame(width: compact ? 3 : 6, height: compact ? 3 : 6)
                            }
                        }.frame(width: compact ? 19 : 38)
                    }.padding(compact ? 6 : 9).frame(maxHeight: .infinity)
                }
                .modifier(IntentColoredSurface(fill: DynamacPalette.cobalt))
            }
        }
        .padding(9).padding(.top, 5)
        .background(DynamacChrome.cardFill(for: style), in: RoundedRectangle(cornerRadius: 16))
        .overlay(alignment: .top) { Capsule().fill(.black).frame(width: 58, height: 6).padding(.top, 2) }
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(DynamacGlass.edgeStroke(for: style), lineWidth: 0.7))
        .accessibilityHidden(true)
        .onAppear { visible = true }
        .onDisappear { visible = false }
    }
}
