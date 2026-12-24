import XCTest
@testable import DynamacKit

final class WeatherModelTests: XCTestCase {
    private let sample = """
    {"utc_offset_seconds":3600,
     "current":{"time":"2026-10-21T10:00","temperature_2m":17.6,"weather_code":2,"is_day":1},
     "hourly":{"time":["2026-10-21T09:00","2026-10-21T10:00","2026-10-21T11:00","2026-10-21T12:00"],
               "temperature_2m":[16.9,17.6,18.4,null],
               "weather_code":[1,2,61,3],
               "precipitation_probability":[0,10,70,20],
               "is_day":[1,1,1,1]},
     "daily":{"temperature_2m_max":[21.3],"temperature_2m_min":[12.2]}}
    """

    private let multiDay = """
    {"utc_offset_seconds":0,
     "current":{"time":"2026-10-21T10:00","temperature_2m":15,"weather_code":0,"is_day":1},
     "hourly":{"time":["2026-10-21T10:00","2026-10-22T09:00","2026-10-22T10:00"],
               "temperature_2m":[15,12,14],"weather_code":[0,61,3],
               "precipitation_probability":[0,60,30],"is_day":[1,1,1]},
     "daily":{"time":["2026-10-21","2026-10-22","2026-10-23"],"weather_code":[0,61,95],
              "temperature_2m_max":[16,14,null],"temperature_2m_min":[9,10,8],
              "precipitation_probability_max":[5,70,90]}}
    """

    private func date(_ iso: String) -> Date {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(secondsFromGMT: 3600)
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"; return f.date(from: iso)!
    }

    func testDecodesCurrentHoursAndRange() throws {
        let snapshot = try XCTUnwrap(WeatherDecoder.decode(Data(sample.utf8), now: date("2026-10-21T10:05")))
        XCTAssertEqual(snapshot.currentTemperature, 17.6, accuracy: 0.01)
        XCTAssertEqual(snapshot.currentCondition, .partlyCloudy)
        XCTAssertEqual(snapshot.hours.count, 3, "an hour with a missing temperature is skipped, not guessed")
        XCTAssertEqual(snapshot.hours[2].condition, .rain)
        XCTAssertEqual(snapshot.hours[2].precipitationChance, 70)
        XCTAssertEqual(snapshot.todayHigh ?? 0, 21.3, accuracy: 0.01)
        XCTAssertEqual(snapshot.todayLow ?? 0, 12.2, accuracy: 0.01)
        XCTAssertEqual(snapshot.hours[0].time, date("2026-10-21T09:00"))
    }

    func testDecodesAForecastForEachDay() throws {
        let snapshot = try XCTUnwrap(WeatherDecoder.decode(Data(multiDay.utf8)))
        XCTAssertEqual(snapshot.days.map(\.key), ["2026-10-21", "2026-10-22"], "a day with no high is dropped, not guessed")
        let tomorrow = try XCTUnwrap(snapshot.day(forKey: "2026-10-22"))
        XCTAssertEqual(tomorrow.condition, .rain)
        XCTAssertEqual(tomorrow.high, 14, accuracy: 0.01)
        XCTAssertEqual(tomorrow.precipitationChance, 70)
        XCTAssertNil(snapshot.day(forKey: "2026-11-30"))
        XCTAssertEqual(snapshot.hours(onDayKey: "2026-10-22").count, 2)
        XCTAssertEqual(snapshot.hours(onDayKey: "2026-10-21").count, 1)
    }

    func testUpcomingHoursStartAtTheCurrentHour() throws {
        let snapshot = try XCTUnwrap(WeatherDecoder.decode(Data(sample.utf8)))
        let upcoming = snapshot.upcomingHours(from: date("2026-10-21T10:20"), count: 5)
        XCTAssertEqual(upcoming.first?.time, date("2026-10-21T10:00"))
        XCTAssertEqual(upcoming.count, 2)
    }

    func testMalformedAndImplausibleDataIsRejected() {
        XCTAssertNil(WeatherDecoder.decode(Data("{}".utf8)))
        XCTAssertNil(WeatherDecoder.decode(Data(sample.replacingOccurrences(of: "17.6", with: "400").utf8)))
        XCTAssertNil(WeatherDecoder.decode(Data(sample.replacingOccurrences(of: "\"weather_code\":[1,2,61,3]", with: "\"weather_code\":[1]").utf8)))
        XCTAssertNil(WeatherDecoder.decode(Data(sample.replacingOccurrences(of: "3600", with: "999999").utf8)))
    }

    func testConditionMapping() {
        XCTAssertEqual(WeatherCondition(wmoCode: 0), .clear)
        XCTAssertEqual(WeatherCondition(wmoCode: 45), .fog)
        XCTAssertEqual(WeatherCondition(wmoCode: 53), .drizzle)
        XCTAssertEqual(WeatherCondition(wmoCode: 81), .rain)
        XCTAssertEqual(WeatherCondition(wmoCode: 75), .snow)
        XCTAssertEqual(WeatherCondition(wmoCode: 96), .thunder)
        XCTAssertEqual(WeatherCondition(wmoCode: 999), .cloudy)
        XCTAssertEqual(WeatherCondition.clear.label(isDay: false), "Clear")
    }

    func testCelsiusIsDefaultAndFahrenheitIsConverted() {
        XCTAssertEqual(WeatherFormat.temperature(17.6, fahrenheit: false), "18°")
        XCTAssertEqual(WeatherFormat.temperature(17.6, fahrenheit: false, unit: true), "18°C")
        XCTAssertEqual(WeatherFormat.temperature(0, fahrenheit: true, unit: true), "32°F")
        XCTAssertEqual(WeatherFormat.temperature(-0.2, fahrenheit: false), "0°")
    }
}
