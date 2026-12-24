//
//  IntentCalendarDateLabel.swift
//  Black ink dates + 2px month color left bar — parity with CalendarDateLabel.tsx
//  Holidays / birthdays sit under the date as compact chips.
//

import Defaults
import SwiftUI

struct IntentCalendarDateLabel: View {
    let day: IntentDayBand
    var onSelectMarker: ((IntentScheduledEvent) -> Void)?

    @ObservedObject private var board = IntentPlanBoard.shared
    @ObservedObject private var weather = WeatherService.shared
    @Default(.weatherEnabled) private var weatherEnabled
    @Default(.weatherFahrenheit) private var fahrenheit

    init(day: IntentDayBand, onSelectMarker: ((IntentScheduledEvent) -> Void)? = nil) {
        self.day = day
        self.onSelectMarker = onSelectMarker
    }

    private var markers: [IntentScheduledEvent] {
        day.events.filter(\.isDayObservance)
    }

    var body: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(IntentPalette.monthBarColor(day.monthLabel))
                .frame(width: 1)

            VStack(alignment: .leading, spacing: 2) {
                Text(String(day.dayLabel.prefix(3)).uppercased())
                    .font(.system(size: 8, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(IntentPalette.ink.opacity(0.62))

                Text(String(format: "%02d", day.date))
                    .font(.system(size: 24, weight: .bold))
                    .monospacedDigit()
                    .tracking(-0.5)
                    .foregroundStyle(IntentPalette.ink)

                Text(day.monthLabel)
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(IntentPalette.ink)

                if weatherEnabled, let forecast = weather.snapshot?.day(forKey: day.key) {
                    HStack(spacing: 2) {
                        WeatherGlyph(condition: forecast.condition, isDay: true, size: 14, animated: false)
                        Text(WeatherFormat.temperature(forecast.high, fahrenheit: fahrenheit))
                            .font(.system(size: 10, weight: .bold)).monospacedDigit()
                            .foregroundStyle(IntentPalette.ink)
                    }
                    .padding(.top, 2)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Forecast high \(WeatherFormat.temperature(forecast.high, fahrenheit: fahrenheit, unit: true)), \(forecast.condition.label(isDay: true))")
                }

                if day.isToday {
                    Text("TODAY")
                        .font(.system(size: 7, weight: .semibold))
                        .tracking(1)
                        .foregroundStyle(IntentPalette.ink)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(IntentPalette.ink.opacity(0.12)))
                        .padding(.top, 2)
                }

                if !markers.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(markers.prefix(3)) { marker in
                            markerChip(marker)
                        }
                    }
                    .padding(.top, 4)
                }
            }
            .padding(.leading, 6)
            .padding(.vertical, 2)
        }
        .frame(width: 48, alignment: .leading)
        .onAppear { if weatherEnabled { weather.refreshIfNeeded() } }
    }

    private func markerChip(_ event: IntentScheduledEvent) -> some View {
        let fill = IntentPalette.categoryColor(event.category, custom: board.customCategories)
        let kind = event.category.builtIn == .birthday ? "BDAY" : "HOL"
        return Button {
            onSelectMarker?(event)
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(kind)
                    .font(.system(size: 6, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                Text(event.title)
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(fill))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(IntentPalette.categoryLabel(event.category)): \(event.title)")
    }
}
