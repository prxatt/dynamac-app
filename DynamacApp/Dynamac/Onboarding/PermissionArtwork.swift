import Defaults
import SwiftUI

/// Decorative art above a setup screen. It never implies that anything is already connected.
struct PermissionArtwork: View {
    let step: OnboardingStep
    let symbol: String
    let tagline: String
    @Default(.dynamacGlassStyle) private var style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var windowActive = true

    var body: some View {
        Group {
            switch step {
            case .calendarPermission, .remindersPermission:
                OnboardingNotchPreview(style: style)
                    .frame(width: 240, height: 104)
            case .agentLiveStatus:
                HStack(spacing: 18) {
                    ForEach(Array([DynamacPalette.cobalt, DynamacPalette.persimmon, Color.green].enumerated()), id: \.offset) { _, color in
                        AgentFluidOrb(
                            color: color, working: windowActive && !reduceMotion, unread: false,
                            attention: false, size: 56)
                    }
                }
                .frame(maxWidth: .infinity)
            default:
                iconTile
            }
        }
        .frame(height: 104)
        .modifier(OnboardingArtworkMotion())
        .accessibilityHidden(true)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { note in
            if (note.object as? NSWindow)?.identifier?.rawValue == "OnboardingWindow" { windowActive = false }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
            if (note.object as? NSWindow)?.identifier?.rawValue == "OnboardingWindow" { windowActive = true }
        }
    }

    private var iconTile: some View {
        HStack(spacing: 16) {
            ZStack(alignment: .bottomTrailing) {
                RoundedRectangle(cornerRadius: 16)
                    .fill(LinearGradient(
                        colors: [DynamacPalette.cobalt, Color(red: 0.02, green: 0.2, blue: 0.62)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.35), lineWidth: 0.7))
                Image(systemName: symbol)
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Image("DynamacBrand")
                    .resizable().frame(width: 22, height: 22)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .padding(8)
            }
            .frame(width: 104, height: 104)
            if !tagline.isEmpty {
                Text(tagline)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DynamacChrome.primaryLabel(for: style))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
