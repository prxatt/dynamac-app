import Defaults
import SwiftUI

/// A selectable music source with a one-line description.
struct MusicOptionCard: View {
    let choice: MediaControllerType
    let isSelected: Bool
    let action: () -> Void
    @Default(.dynamacGlassStyle) private var style

    private var detail: String {
        switch choice {
        case .nowPlaying: return "Detects music from supported apps and browsers."
        case .spotify: return "Uses the Spotify app."
        case .appleMusic: return "Uses the Apple Music app."
        case .youtubeMusic: return "Uses Pear Desktop with its API plugin enabled."
        }
    }

    private var indicatorSymbol: String {
        isSelected ? "checkmark.circle.fill" : "circle"
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(choice.rawValue).font(.system(size: 14, weight: .semibold))
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundStyle(DynamacChrome.secondaryLabel(for: style))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: indicatorSymbol)
                    .font(.system(size: 18))
                    .foregroundStyle(isSelected ? SettingsInk.accent(for: style) : DynamacChrome.tertiaryLabel(for: style))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DynamacChrome.cardFill(for: style), in: RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(isSelected ? SettingsInk.accent(for: style) : DynamacChrome.cardStroke(for: style), lineWidth: 1.5))
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(choice.rawValue)
        .accessibilityValue(detail)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
