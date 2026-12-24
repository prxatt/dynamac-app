import Defaults
import SwiftUI

/// Hourly forecast that takes the place of today's plans.
struct IntentWeatherHourly: View {
    var dayKey: String
    var isToday: Bool
    @ObservedObject private var weather = WeatherService.shared
    @ObservedObject private var board = IntentPlanBoard.shared
    @Default(.weatherFahrenheit) private var fahrenheit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let snapshot = weather.snapshot {
                header(snapshot)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(shownHours(snapshot).enumerated()), id: \.element.id) { index, hour in
                            hourCell(hour, isNow: isToday && index == 0)
                        }
                    }.padding(.vertical, 2)
                }
                Text("Weather data by Open-Meteo.com").font(.system(size: 10, weight: .medium)).opacity(0.6)
            } else {
                message
            }
        }
        .foregroundStyle(IntentPalette.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { weather.refreshIfNeeded() }
    }

    /// Today: the current hour onward. Another day: its whole day.
    private func shownHours(_ snapshot: WeatherSnapshot) -> [WeatherHour] {
        isToday ? snapshot.upcomingHours() : snapshot.hours(onDayKey: dayKey)
    }

    private func header(_ snapshot: WeatherSnapshot) -> some View {
        let forecast = snapshot.day(forKey: dayKey)
        let high = isToday ? snapshot.todayHigh : forecast?.high
        let low = isToday ? snapshot.todayLow : forecast?.low
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 1) {
                Group {
                    if isToday {
                        Text("\(WeatherFormat.temperature(snapshot.currentTemperature, fahrenheit: fahrenheit, unit: true)) · \(snapshot.currentCondition.label(isDay: snapshot.currentIsDay))")
                    } else if let forecast {
                        Text("\(WeatherFormat.temperature(forecast.high, fahrenheit: fahrenheit, unit: true)) · \(forecast.condition.label(isDay: true))")
                    } else {
                        Text("No forecast yet")
                    }
                }.font(.system(size: 14, weight: .bold)).lineLimit(1)
                HStack(spacing: 6) {
                    if let high, let low {
                        Text("H \(WeatherFormat.temperature(high, fahrenheit: fahrenheit))  L \(WeatherFormat.temperature(low, fahrenheit: fahrenheit))")
                    }
                    if !isToday, let chance = forecast?.precipitationChance, chance >= 20 { Text("\(chance)% rain") }
                    let place = Defaults[.weatherPlaceName]
                    if !place.isEmpty { Text(place).lineLimit(1) }
                }.font(.system(size: 10, weight: .medium)).opacity(0.8)
            }
            Spacer(minLength: 6)
            Button { withAnimation(.easeInOut(duration: 0.2)) { board.showWeather = false } } label: {
                Label("Plans", systemImage: "calendar").font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 9).frame(height: 24)
                    .background(Capsule().fill(.white.opacity(0.25)))
            }.buttonStyle(.plain).accessibilityLabel("Back to your plans")
        }
    }

    private func hourCell(_ hour: WeatherHour, isNow: Bool) -> some View {
        VStack(spacing: 4) {
            Text(WeatherFormat.hourLabel(hour.time)).font(.system(size: 10, weight: .semibold))
            WeatherGlyph(condition: hour.condition, isDay: hour.isDay, size: 28, animated: isNow)
            Text(WeatherFormat.temperature(hour.temperature, fahrenheit: fahrenheit)).font(.system(size: 13, weight: .bold)).monospacedDigit()
            Text(hour.precipitationChance.map { $0 >= 20 ? "\($0)%" : " " } ?? " ")
                .font(.system(size: 10, weight: .semibold)).foregroundStyle(Color(red: 0.05, green: 0.25, blue: 0.7))
        }
        .frame(width: 52).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(isNow ? 0.38 : 0.22)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(WeatherFormat.hourLabel(hour.time)), \(WeatherFormat.temperature(hour.temperature, fahrenheit: fahrenheit, unit: true)), \(hour.condition.label(isDay: hour.isDay))\(hour.precipitationChance.map { $0 >= 20 ? ", \($0) percent chance of precipitation" : "" } ?? "")")
    }

    @ViewBuilder
    private var message: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch weather.status {
            case .needsPermission, .idle:
                Text("Local weather").font(.system(size: 14, weight: .bold))
                Text("DynaMac needs your approximate location, rounded to about 10 km, only to show the forecast.").font(.system(size: 11)).opacity(0.85)
                action("Allow location") { weather.requestLocation() }
            case .denied:
                Text("Location is off").font(.system(size: 14, weight: .bold))
                Text("Choose a city in Settings, Planning, or allow location in System Settings.").font(.system(size: 11)).opacity(0.85)
            case .failed:
                Text("Weather unavailable").font(.system(size: 14, weight: .bold))
                Text("Check your connection, then try again.").font(.system(size: 11)).opacity(0.85)
                action("Try again") { weather.refreshIfNeeded() }
            case .locating, .loading, .ready:
                ProgressView().controlSize(.small)
                Text("Getting the forecast").font(.system(size: 11)).opacity(0.85)
            }
            Button { withAnimation(.easeInOut(duration: 0.2)) { board.showWeather = false } } label: { Text("Back to plans").font(.system(size: 10, weight: .medium)).underline() }.buttonStyle(.plain)
        }
    }

    private func action(_ title: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(title).font(.system(size: 11, weight: .semibold)).padding(.horizontal, 12).frame(height: 26)
                .background(Capsule().fill(.white.opacity(0.3)))
        }.buttonStyle(.plain)
    }
}
