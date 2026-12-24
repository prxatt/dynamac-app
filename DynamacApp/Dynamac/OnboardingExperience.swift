import SwiftUI
import AppKit
import Defaults

enum OnboardingFeature: Int, CaseIterable {
    case playing, intent, shelf, extras
    var title: String {
        switch self {
        case .playing: return "Now Playing"
        case .intent: return "Intent"
        case .shelf: return "Shelf"
        case .extras: return "A little more magic."
        }
    }
    var detail: String {
        switch self {
        case .playing: return "Your music and your working agents.\nTogether in the notch."
        case .intent: return "See your day and the weather. Make a to-do.\nFind your focus."
        case .shelf: return "Drop files into reach.\nShare them with AirDrop."
        case .extras: return "Mirror. Battery. App connections.\nChoose what you want to enable."
        }
    }
}

struct OnboardingExperience: View {
    let feature: OnboardingFeature
    let onNext: () -> Void
    let onSkip: () -> Void
    var onBack: (() -> Void)? = nil
    @Default(.dynamacGlassStyle) private var style
    @State private var paused = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                if let onBack {
                    Button(action: onBack) { Image(systemName: "chevron.left") }
                        .buttonStyle(.borderless).accessibilityLabel("Previous introduction")
                        .keyboardShortcut(.leftArrow, modifiers: [.command])
                } else {
                    Image("DynamacBrand").resizable().frame(width: 26, height: 26).accessibilityHidden(true)
                }
                Spacer()
                Button { paused.toggle() } label: {
                    Image(systemName: paused ? "play.circle" : "pause.circle")
                }.buttonStyle(.borderless)
                    .accessibilityLabel(paused ? "Play illustration" : "Pause illustration")
                    .help(paused ? "Play illustration" : "Pause illustration")
            }.foregroundStyle(style == .liquidLight ? DynamacPalette.cobalt : DynamacPalette.cobaltInkOnDark)
            HStack(spacing: 14) {
                ForEach(OnboardingFeature.allCases.filter { $0 != .extras }, id: \.rawValue) { tab in
                    Text(tab.title).font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(feature == tab ? Color.white : DynamacChrome.secondaryLabel(for: style))
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(feature == tab ? DynamacPalette.cobalt : .clear, in: Capsule())
                }
            }.accessibilityElement(children: .ignore)
                .accessibilityLabel(feature == .extras ? "Optional features" : "Introduction, \(feature.rawValue + 1) of 3, \(feature.title)")
            VStack(alignment: .leading, spacing: 14) {
                OnboardingFeatureScene(feature: feature, style: style, paused: paused)
                    .scaleEffect(0.82).frame(height: 228)
                Text(feature.title).font(.system(size: 34, weight: .semibold)).tracking(-0.8)
                    .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text(feature.detail).font(.system(size: 16))
                    .foregroundStyle(DynamacChrome.secondaryLabel(for: style))
                    .fixedSize(horizontal: false, vertical: true)
                if feature == .extras { SurfaceTensionCredit(showsSourceLine: true).padding(.top, 4) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            HStack {
                Button(feature == .extras ? "Start using DynaMac" : "Skip setup", action: onSkip)
                    .buttonStyle(.borderless).tint(.primary)
                Spacer()
                Button(feature == .extras ? "Set up extras" : "Continue", action: onNext)
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }.controlSize(.large)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Native, layered perspective scenes. All labels are illustrative feature names, not live telemetry.
struct OnboardingFeatureScene: View {
    let feature: OnboardingFeature
    let style: DynamacGlassStyle
    var paused = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var windowActive = true
    @State private var epoch = Date()
    private var ink: Color { DynamacChrome.primaryLabel(for: style) }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: paused || reduceMotion || !visible || !windowActive)) { clock in
            let t = reduceMotion ? 0 : clock.date.timeIntervalSince(epoch)
            ZStack {
                Ellipse().fill((feature == .intent ? DynamacPalette.persimmon : DynamacPalette.cobalt).opacity(0.16))
                    .frame(width: 250, height: 80).blur(radius: 28).offset(y: 90)
                switch feature {
                case .playing: playing(t)
                case .intent: intent(t)
                case .shelf: shelf(t)
                case .extras: extras(t)
                }
            }.frame(width: 344, height: 278)
        }
        .accessibilityHidden(true)
        .onAppear { epoch = Date(); visible = true }
        .onDisappear { visible = false }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { event in
            if (event.object as? NSWindow)?.identifier?.rawValue == "OnboardingWindow" { windowActive = false }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { event in
            if (event.object as? NSWindow)?.identifier?.rawValue == "OnboardingWindow" { windowActive = true }
        }
    }

    private func playing(_ t: Double) -> some View {
        ZStack {
            OnboardingVinyl(time: t)
                .frame(width: 190, height: 190)
                .rotation3DEffect(.degrees(-10), axis: (x: 1, y: 0, z: 0))
                .shadow(color: .black.opacity(0.3), radius: 14, x: 3, y: 14)
                .offset(x: 68, y: -25 + 3 * sin(t * 0.5))
            ZStack(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: 19)
                    .fill(LinearGradient(colors: [Color(red: 0.13, green: 0.19, blue: 0.28),
                        Color(red: 0.025, green: 0.05, blue: 0.09), Color(red: 0.075, green: 0.13, blue: 0.2)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay {
                        LinearGradient(colors: [.clear, .white.opacity(0.13), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 56, height: 210).rotationEffect(.degrees(-22))
                            .offset(x: 8 + 28 * sin(t * 0.4), y: 8)
                    }
                Image("DynamacMark").resizable().renderingMode(.template).scaledToFit()
                    .foregroundStyle(LinearGradient(colors: [Color(red: 0.8, green: 0.9, blue: 1),
                        DynamacPalette.cobaltInkOnDark, DynamacPalette.cobalt],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 102, height: 110)
                    .shadow(color: .black.opacity(0.5), radius: 5, x: 0, y: 5)
                    .frame(width: 170, height: 152)
                    .offset(y: -12)
                HStack {
                    Text("DynaMac").font(.system(size: 10, weight: .medium)).tracking(0.7)
                    Spacer()
                    Circle().fill(DynamacPalette.persimmon).frame(width: 4, height: 4)
                }.foregroundStyle(.white.opacity(0.8)).padding(17)
            }.frame(width: 170, height: 170).clipShape(RoundedRectangle(cornerRadius: 19))
                .overlay(RoundedRectangle(cornerRadius: 19).strokeBorder(.white.opacity(0.5), lineWidth: 0.7))
                .rotation3DEffect(.degrees(-13 + 3 * sin(t * 0.35)), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                .rotationEffect(.degrees(-7)).shadow(color: .black.opacity(0.3), radius: 14, x: 0, y: 15)
                .offset(x: -68, y: -25 + 3 * sin(t * 0.5))
            glassPlate {
                HStack(spacing: 14) {
                    Image(systemName: "play.fill").font(.system(size: 14)).foregroundStyle(ink)
                    OnboardingWaveform(time: t, color: style == .liquidLight ? DynamacPalette.cobalt : DynamacPalette.cobaltInkOnDark)
                        .frame(width: 94, height: 25)
                    HStack(spacing: 5) {
                        ForEach(0..<3) { index in
                            AgentFluidOrb(color: [DynamacPalette.cobalt, DynamacPalette.persimmon, Color.green][index],
                                working: !paused && !reduceMotion && windowActive, unread: false, attention: false, size: 28, animationTime: t)
                        }
                    }
                }.padding(16)
            }.offset(y: 95 + 3 * sin(t * 0.5))
        }
    }

    private func intent(_ t: Double) -> some View {
        ZStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("Today").font(.system(size: 13, weight: .semibold))
                Text(Date.now.formatted(.dateTime.day())).font(.system(size: 60, weight: .bold)).monospacedDigit()
                HStack(spacing: 8) { Image(systemName: "calendar"); Text("Calendar") }.font(.system(size: 12, weight: .medium))
                HStack(spacing: 8) { Image(systemName: "checklist"); Text("To-dos") }.font(.system(size: 12, weight: .medium))
            }.foregroundStyle(IntentPalette.ink).padding(22).frame(width: 168, alignment: .leading)
                .modifier(IntentColoredSurface(fill: DynamacPalette.persimmon))
                .rotation3DEffect(.degrees(12 + 2 * sin(t * 0.3)), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                .rotationEffect(.degrees(-7)).shadow(color: .black.opacity(0.22), radius: 16, x: 0, y: 16)
                .offset(x: -70, y: -17 + 4 * sin(t * 0.5))
            VStack(alignment: .leading, spacing: 12) {
                Text("Focus").font(.system(size: 14, weight: .semibold))
                Text("25 min").font(.system(size: 30, weight: .bold)).monospacedDigit()
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(21), spacing: 5), count: 5), spacing: 5) {
                    ForEach(0..<25) { index in
                        let breath = (1 - cos(t * .pi / 6)) / 2
                        let contour = (1 + cos(Double(index / 5 + index % 5) * 0.65 - breath)) / 2
                        RoundedRectangle(cornerRadius: 4).fill(DynamacPalette.sunshine.opacity(0.15 + 0.85 * contour * (0.45 + 0.55 * breath)))
                            .frame(width: 21, height: 21)
                    }
                }
            }.foregroundStyle(.white).padding(20).frame(width: 176)
                .modifier(IntentColoredSurface(fill: DynamacPalette.cobalt))
                .rotation3DEffect(.degrees(-13 + 2 * cos(t * 0.3)), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                .rotationEffect(.degrees(6)).shadow(color: .black.opacity(0.27), radius: 18, x: 0, y: 18)
                .offset(x: 67, y: 12 + 4 * sin(t * 0.5 + 1))
        }
    }

    private func shelf(_ t: Double) -> some View {
        ZStack {
            ForEach(0..<3) { index in
                let phase = (t * 0.12 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
                Circle().stroke(DynamacPalette.cobaltInkOnDark.opacity(0.3 * (1 - phase)), lineWidth: 1.2)
                    .frame(width: 76 + phase * 186, height: 76 + phase * 186)
                    .rotation3DEffect(.degrees(58), axis: (x: 1, y: 0, z: 0))
                    .offset(y: 76)
            }
            glassPlate {
                HStack(spacing: 10) {
                    Image(systemName: "airplay.audio").font(.system(size: 24, weight: .light))
                    Text("AirDrop").font(.system(size: 18, weight: .semibold))
                }.foregroundStyle(ink).padding(.horizontal, 22).padding(.vertical, 16)
            }.offset(y: 95)
            ForEach(0..<3) { index in
                let color = [DynamacPalette.persimmon, DynamacPalette.cobalt, DynamacPalette.sunshine][index]
                let symbol = ["doc.text", "photo", "waveform"][index]
                ZStack {
                    RoundedRectangle(cornerRadius: 17).fill(color)
                    Image(systemName: symbol).font(.system(size: 38, weight: .light))
                        .foregroundStyle(index == 1 ? Color.white : IntentPalette.ink)
                    RoundedRectangle(cornerRadius: 17).strokeBorder(.white.opacity(0.55), lineWidth: 0.7)
                }.frame(width: 105, height: 137)
                    .overlay(alignment: .topLeading) {
                        Rectangle().fill(.white.opacity(0.16)).frame(width: 28, height: 137).blur(radius: 9)
                            .offset(x: CGFloat(26 + 24 * sin(t * 0.5 + Double(index))))
                            .clipShape(RoundedRectangle(cornerRadius: 17))
                    }
                    .rotation3DEffect(.degrees(Double(index - 1) * -17 + 3 * sin(t * 0.4)), axis: (x: 0, y: 1, z: 0), perspective: 0.65)
                    .rotationEffect(.degrees(Double(index - 1) * 12))
                    .shadow(color: .black.opacity(0.24), radius: 12, x: 0, y: 16)
                    .offset(x: CGFloat(index - 1) * 99, y: -31 + 7 * sin(t * 0.6 + Double(index) * 0.8))
            }
        }
    }

    private func extras(_ t: Double) -> some View {
        ZStack {
            Circle().stroke(DynamacChrome.secondaryLabel(for: style).opacity(0.18), lineWidth: 0.7)
                .frame(width: 220, height: 220)
                .rotation3DEffect(.degrees(28), axis: (x: 1, y: 0, z: 0))
            Image("DynamacBrand").resizable().frame(width: 114, height: 114)
                .rotation3DEffect(.degrees(12 * sin(t * 0.35)), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
                .shadow(color: .black.opacity(0.28), radius: 20, x: 0, y: 16)
                .offset(y: 4 * sin(t * 0.5))
            ForEach(0..<3) { index in
                let angle = Double(index) * 2 * .pi / 3 - .pi / 2 + 0.035 * sin(t * 0.4)
                glassPlate {
                    Image(systemName: ["camera", "battery.100percent.bolt", "point.3.connected.trianglepath.dotted"][index])
                        .font(.system(size: 21, weight: .medium)).foregroundStyle(ink)
                        .frame(width: 54, height: 54)
                }.offset(x: cos(angle) * 112, y: sin(angle) * 112)
            }
        }
    }

    private func glassPlate<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .background(DynamacChrome.cardFill(for: style), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(DynamacGlass.edgeStroke(for: style), lineWidth: 0.7))
            .shadow(color: .black.opacity(0.18), radius: 12, x: 0, y: 10)
    }
}

private struct OnboardingWaveform: View {
    let time: Double
    let color: Color
    var body: some View {
        Canvas { context, size in
            for index in 0..<22 {
                let amplitude = 0.2 + 0.8 * abs(sin(Double(index) * 0.51 + time * 1.2))
                let height = size.height * amplitude
                let rect = CGRect(x: Double(index) * size.width / 22, y: (size.height - height) / 2, width: 2, height: height)
                context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(color))
            }
        }
    }
}

/// Gentle perspective and traveling reflection keep optional setup in the same visual world.
struct OnboardingArtworkMotion: ViewModifier {
    var enabled = true
    @State private var windowActive = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var epoch = Date()
    func body(content: Content) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: !enabled || reduceMotion || !visible || !windowActive)) { clock in
            let t = !enabled || reduceMotion ? 0 : clock.date.timeIntervalSince(epoch)
            content
                .overlay {
                    GeometryReader { geometry in
                        LinearGradient(colors: [.clear, .white.opacity(enabled ? 0.07 : 0), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geometry.size.width * 0.45)
                            .offset(x: geometry.size.width * (0.2 + 0.5 * sin(t * 0.35)))
                    }.clipShape(RoundedRectangle(cornerRadius: 16)).allowsHitTesting(false)
                }
                .rotation3DEffect(.degrees(!enabled || reduceMotion ? 0 : 2 * sin(t * 0.4)), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
        }
        .onAppear { visible = true; epoch = Date() }
        .onDisappear { visible = false }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { event in
            if (event.object as? NSWindow)?.identifier?.rawValue == "OnboardingWindow" { windowActive = false }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { event in
            if (event.object as? NSWindow)?.identifier?.rawValue == "OnboardingWindow" { windowActive = true }
        }
    }
}

/// Real record geometry, with fine grooves and a reflected light band rather than a flat black disc.
private struct OnboardingVinyl: View {
    let time: Double
    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(white: 0.2), Color(white: 0.035), Color(white: 0.085)],
                startPoint: .topLeading, endPoint: .bottomTrailing))
            Canvas { context, size in
                let edge = min(size.width, size.height)
                for index in 0..<22 {
                    let inset = edge * (0.025 + Double(index) * 0.013)
                    let rect = CGRect(x: inset, y: inset, width: edge - 2 * inset, height: edge - 2 * inset)
                    context.stroke(Path(ellipseIn: rect), with: .linearGradient(
                        Gradient(colors: [.white.opacity(0.25), .white.opacity(0.025), .white.opacity(0.12)]),
                        startPoint: .zero, endPoint: CGPoint(x: edge, y: edge)), lineWidth: index % 4 == 0 ? 0.7 : 0.35)
                }
            }
            AngularGradient(colors: [.clear, .white.opacity(0.2), .clear, .clear, .white.opacity(0.11), .clear], center: .center)
                .rotationEffect(.degrees(time * 7)).clipShape(Circle())
            Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.65), .white.opacity(0.08), .white.opacity(0.3)],
                startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
            Circle().fill(LinearGradient(colors: [DynamacPalette.persimmon, Color(red: 0.82, green: 0.25, blue: 0.1)],
                startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 58, height: 58)
                .overlay(Circle().inset(by: 4).strokeBorder(.white.opacity(0.2), lineWidth: 0.5))
                .overlay {
                    Image("DynamacMark").resizable().renderingMode(.template).scaledToFit()
                        .foregroundStyle(IntentPalette.ink.opacity(0.75)).frame(width: 12, height: 13).offset(y: -15)
                }.rotationEffect(.degrees(time * 7))
            Circle().fill(Color(white: 0.025)).frame(width: 8, height: 8)
                .overlay(Circle().strokeBorder(.white.opacity(0.3), lineWidth: 0.7))
                .shadow(color: .black.opacity(0.5), radius: 2, x: 0, y: 1)
        }
    }
}
