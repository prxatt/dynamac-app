import Defaults
import SwiftUI

struct AppearanceSettings: View {
    @Default(.dynamacGlassStyle) private var selected
    @ObservedObject private var coordinator = DynamacViewCoordinator.shared
    private var selectionInk: Color { selected == .liquidLight ? DynamacPalette.cobalt : DynamacPalette.cobaltInkOnDark }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 10) {
                    ForEach(DynamacGlassStyle.allCases) { style in
                        Button { selected = style } label: {
                            VStack(alignment: .leading, spacing: 12) {
                                OnboardingNotchPreview(style: style, compact: true).frame(height: 96)
                                HStack(spacing: 4) {
                                    Text(style == .liquidLight ? "Light glass" : style == .liquidDark ? "Dark glass" : "Solid dark")
                                        .font(.system(size: 11, weight: .semibold))
                                    Spacer(minLength: 0)
                                    Image(systemName: selected == style ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(selected == style ? selectionInk : Color.secondary)
                                }
                            }
                            .padding(10)
                            .background(DynamacChrome.cardFill(), in: RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(selected == style ? selectionInk : DynamacChrome.cardStroke(), lineWidth: selected == style ? 2 : 0.6))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(style.displayName)
                        .accessibilityAddTraits(selected == style ? .isSelected : [])
                    }
                }
                Text("Glass follows your wallpaper. Solid dark keeps the surface opaque.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                SettingsCard {
                    Toggle("Always show tabs", isOn: $coordinator.alwaysShowTabs)
                    Divider()
                    Defaults.Toggle("Show settings button", key: .settingsIconInNotch)
                    Divider()
                    Defaults.Toggle("Tint player with album colors", key: .playerColorTinting)
                }
                Label("Your Mac’s contrast and transparency preferences are respected.", systemImage: "accessibility")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24).padding(.bottom, 24)
        }
    }
}
