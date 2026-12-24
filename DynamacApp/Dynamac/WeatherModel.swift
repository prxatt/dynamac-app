import Foundation

/// Weather as DynaMac shows it. Everything here is pure so decoding and formatting are testable.
enum WeatherCondition: String, Equatable, Sendable {
    case clear, partlyCloudy, cloudy, fog, drizzle, rain, snow, thunder

    /// WMO weather interpretation codes, as returned by Open-Meteo.
    init(wmoCode code: Int) {
        switch code {
        case 0, 1: self = .clear
        case 2: self = .partlyCloudy
        case 3: self = .cloudy
        case 45, 48: self = .fog
        case 51...57: self = .drizzle
        case 61...67, 80...82: self = .rain
        case 71...77, 85, 86: self = .snow
        case 95...99: self = .thunder
        default: self = .cloudy
        }
    }

    func label(isDay: Bool) -> String {
        switch self {
        case .clear: return isDay ? "Sunny" : "Clear"
        case .partlyCloudy: return "Partly cloudy"
        case .cloudy: return "Cloudy"
        case .fog: return "Fog"
        case .drizzle: return "Drizzle"
        case .rain: return "Rain"
        case .snow: return "Snow"
        case .thunder: return "Thunderstorm"
        }
    }
}

/// One day of the forecast. `key` is the calendar day as yyyy-MM-dd in the forecast's own time zone.
struct WeatherDay: Equatable, Identifiable, Sendable {
    var id: String { key }
    var key: String
    var high: Double
    var low: Double
    var condition: WeatherCondition
    var precipitationChance: Int?
}

struct WeatherHour: Equatable, Identifiable, Sendable {
    var id: Date { time }
    var dayKey: String = ""
    var time: Date
    var temperature: Double
    var condition: WeatherCondition
    var isDay: Bool
    var precipitationChance: Int?
}

struct WeatherSnapshot: Equatable, Sendable {
    var fetchedAt: Date
    var currentTemperature: Double
    var currentCondition: WeatherCondition
    var currentIsDay: Bool
    var hours: [WeatherHour]
    var todayHigh: Double?
    var todayLow: Double?
    /// Up to 14 days, starting today. Days past the forecast horizon are simply absent.
    var days: [WeatherDay] = []

    func day(forKey key: String) -> WeatherDay? { days.first { $0.key == key } }

    /// Every hour of one calendar day.
    func hours(onDayKey key: String) -> [WeatherHour] { hours.filter { $0.dayKey == key } }

    /// The current hour first, then the following hours.
    func upcomingHours(from now: Date = Date(), count: Int = 24) -> [WeatherHour] {
        Array(hours.filter { $0.time >= now.addingTimeInterval(-30 * 60) }.prefix(count))
    }
}

enum WeatherFormat {
    /// Celsius is the default; Fahrenheit only when the user chooses it.
    static func temperature(_ celsius: Double, fahrenheit: Bool, unit: Bool = false) -> String {
        let value = fahrenheit ? celsius * 9 / 5 + 32 : celsius
        let rounded = Int(value.rounded())
        return "\(rounded == 0 ? 0 : rounded)°" + (unit ? (fahrenheit ? "F" : "C") : "")
    }

    static func hourLabel(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        if abs(date.timeIntervalSince(now)) < 30 * 60 || calendar.isDate(date, equalTo: now, toGranularity: .hour) { return "Now" }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("j")
        return formatter.string(from: date)
    }
}

enum WeatherDecoder {
    private struct Response: Decodable {
        struct Current: Decodable {
            var temperature_2m: Double
            var weather_code: Int
            var is_day: Int
        }
        struct Hourly: Decodable {
            var time: [String]
            var temperature_2m: [Double?]
            var weather_code: [Int?]
            var precipitation_probability: [Int?]?
            var is_day: [Int?]?
        }
        struct Daily: Decodable {
            var time: [String]?
            var weather_code: [Int?]?
            var temperature_2m_max: [Double?]
            var temperature_2m_min: [Double?]
            var precipitation_probability_max: [Int?]?
        }
        var utc_offset_seconds: Int
        var current: Current
        var hourly: Hourly
        var daily: Daily?
    }

    static func decode(_ data: Data, now: Date = Date()) -> WeatherSnapshot? {
        guard let response = try? JSONDecoder().decode(Response.self, from: data),
              plausible(response.current.temperature_2m),
              abs(response.utc_offset_seconds) <= 18 * 3600 else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: response.utc_offset_seconds)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        let hourly = response.hourly
        let count = hourly.time.count
        guard count > 0, hourly.temperature_2m.count == count, hourly.weather_code.count == count else { return nil }
        var hours: [WeatherHour] = []
        for index in 0..<count {
            guard let time = formatter.date(from: hourly.time[index]),
                  let temperature = hourly.temperature_2m[index], plausible(temperature),
                  let code = hourly.weather_code[index] else { continue }
            let chance = hourly.precipitation_probability?[safe: index].flatMap { $0 }.map { min(100, max(0, $0)) }
            let day = hourly.is_day?[safe: index].flatMap { $0 } ?? 1
            hours.append(WeatherHour(dayKey: String(hourly.time[index].prefix(10)), time: time, temperature: temperature, condition: WeatherCondition(wmoCode: code),
                                     isDay: day == 1, precipitationChance: chance))
        }
        guard !hours.isEmpty else { return nil }
        var days: [WeatherDay] = []
        if let daily = response.daily, let keys = daily.time {
            for (index, key) in keys.enumerated() {
                guard let high = daily.temperature_2m_max[safe: index].flatMap({ $0 }), plausible(high),
                      let low = daily.temperature_2m_min[safe: index].flatMap({ $0 }), plausible(low),
                      key.count == 10 else { continue }
                let code = daily.weather_code?[safe: index].flatMap { $0 } ?? 3
                let chance = daily.precipitation_probability_max?[safe: index].flatMap { $0 }.map { min(100, max(0, $0)) }
                days.append(WeatherDay(key: key, high: high, low: low, condition: WeatherCondition(wmoCode: code), precipitationChance: chance))
            }
        }
        return WeatherSnapshot(fetchedAt: now, currentTemperature: response.current.temperature_2m,
                               currentCondition: WeatherCondition(wmoCode: response.current.weather_code),
                               currentIsDay: response.current.is_day == 1, hours: hours,
                               todayHigh: response.daily?.temperature_2m_max.first.flatMap { $0 },
                               todayLow: response.daily?.temperature_2m_min.first.flatMap { $0 },
                               days: days)
    }

    private static func plausible(_ celsius: Double) -> Bool { celsius.isFinite && (-90...60).contains(celsius) }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
