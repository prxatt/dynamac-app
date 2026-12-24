import Defaults
import SwiftUI

/// Small weather chip under the date. Tapping it swaps today's plans for the hourly forecast.
struct IntentWeatherMini: View {
    /// The day shown in the rail. Today shows the current conditions; later days show that day's forecast.
    var dayKey: String
    var isToday: Bool
    @ObservedObject private var weather = WeatherService.shared
    @ObservedObject private var board = IntentPlanBoard.shared
    @Default(.weatherFahrenheit) private var fahrenheit

    private var forecast: WeatherDay? { weather.snapshot?.day(forKey: dayKey) }
    /// A future day beyond the forecast horizon has nothing to show, so the chip disappears rather than lying.
    private var hasNothingToShow: Bool { !isToday && weather.snapshot != nil && forecast == nil }

    private var needsSetup: Bool { [.needsPermission, .denied, .failed].contains(weather.status) && weather.snapshot == nil }

    var body: some View {
        if hasNothingToShow { EmptyView() } else { chip }
    }

    private var chip: some View {
        Button {
            if needsSetup { weather.requestLocation() } else {
                withAnimation(.easeInOut(duration: 0.2)) { board.showWeather.toggle() }
            }
        } label: {
            HStack(spacing: 3) {
                if let snapshot = weather.snapshot, isToday {
                    WeatherGlyph(condition: snapshot.currentCondition, isDay: snapshot.currentIsDay, size: 24, animated: true)
                    Text(WeatherFormat.temperature(snapshot.currentTemperature, fahrenheit: fahrenheit, unit: true))
                        .font(.system(size: 12, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                } else if let forecast {
                    WeatherGlyph(condition: forecast.condition, isDay: true, size: 24, animated: false)
                    Text(WeatherFormat.temperature(forecast.high, fahrenheit: fahrenheit, unit: true))
                        .font(.system(size: 12, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                } else {
                    Image(systemName: needsSetup ? "location" : "cloud").font(.system(size: 13, weight: .semibold)).frame(width: 24, height: 24)
                    Text(needsSetup ? "Weather" : "…").font(.system(size: 10, weight: .semibold)).lineLimit(1)
                }
            }
            .foregroundStyle(IntentPalette.ink)
            .padding(.horizontal, 5).frame(height: 28)
            .background(Capsule().fill(.white.opacity(board.showWeather ? 0.4 : 0.18)))
        }
        .buttonStyle(.plain)
        .onAppear { weather.refreshIfNeeded() }
        .help(needsSetup ? "Show local weather" : board.showWeather ? "Back to your plans" : "Show the hourly forecast")
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(board.showWeather ? .isSelected : [])
    }

    private var accessibilityText: String {
        guard let snapshot = weather.snapshot else { return needsSetup ? "Show local weather. Needs your approximate location." : "Weather loading" }
        if !isToday, let forecast {
            let high = WeatherFormat.temperature(forecast.high, fahrenheit: fahrenheit, unit: true)
            return "Forecast high \(high), \(forecast.condition.label(isDay: true)). \(board.showWeather ? "Back to plans" : "Show hourly forecast")"
        }
        let temp = WeatherFormat.temperature(snapshot.currentTemperature, fahrenheit: fahrenheit, unit: true)
        return "\(temp), \(snapshot.currentCondition.label(isDay: snapshot.currentIsDay)). \(board.showWeather ? "Back to plans" : "Show hourly forecast")"
    }
}
