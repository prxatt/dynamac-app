import CoreLocation
import Defaults
import Foundation

/// Local weather from Open-Meteo. Location is approximate (rounded to ~10 km) and only requested
/// after the user taps the weather chip. No polling: it refreshes when the weather is shown and stale.
@MainActor
final class WeatherService: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = WeatherService()

    enum Status: Equatable { case idle, needsPermission, denied, locating, loading, ready, failed }

    @Published private(set) var snapshot: WeatherSnapshot?
    @Published private(set) var status: Status = .idle

    private let manager = CLLocationManager()
    private var inFlight: Task<Void, Never>?
    private static let freshFor: TimeInterval = 20 * 60

    override private init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyReduced
    }

    var isFresh: Bool {
        guard let snapshot else { return false }
        return Date().timeIntervalSince(snapshot.fetchedAt) < Self.freshFor
    }

    /// Called whenever weather is on screen. Never prompts for permission.
    func refreshIfNeeded() {
        guard Defaults[.weatherEnabled], !isFresh, inFlight == nil else { return }
        if let lat = Defaults[.weatherManualLatitude], let lon = Defaults[.weatherManualLongitude] {
            fetch(latitude: lat, longitude: lon)
            return
        }
        switch manager.authorizationStatus {
        case .authorized, .authorizedAlways: status = .locating; manager.requestLocation()
        case .notDetermined: status = .needsPermission
        default: status = .denied
        }
    }

    /// The user asked for weather: this is the only place that raises the permission prompt.
    func requestLocation() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorized, .authorizedAlways: status = .locating; manager.requestLocation()
        default: status = .denied
        }
    }

    func useManualPlace(named name: String) async -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var parts = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search") else { return false }
        parts.queryItems = [.init(name: "name", value: trimmed), .init(name: "count", value: "1"),
                            .init(name: "language", value: "en"), .init(name: "format", value: "json")]
        guard let url = parts.url, let data = try? await Self.session.data(from: url).0,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let first = (object["results"] as? [[String: Any]])?.first,
              let lat = first["latitude"] as? Double, let lon = first["longitude"] as? Double,
              (-90...90).contains(lat), (-180...180).contains(lon) else { return false }
        Defaults[.weatherManualLatitude] = Self.rounded(lat)
        Defaults[.weatherManualLongitude] = Self.rounded(lon)
        Defaults[.weatherPlaceName] = (first["name"] as? String) ?? trimmed
        snapshot = nil
        refreshIfNeeded()
        return true
    }

    func useCurrentLocation() {
        Defaults[.weatherManualLatitude] = nil
        Defaults[.weatherManualLongitude] = nil
        Defaults[.weatherPlaceName] = ""
        snapshot = nil
        requestLocation()
    }

    private static func rounded(_ value: Double) -> Double { (value * 10).rounded() / 10 }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    private func fetch(latitude: Double, longitude: Double) {
        guard var parts = URLComponents(string: "https://api.open-meteo.com/v1/forecast") else { return }
        parts.queryItems = [
            .init(name: "latitude", value: String(Self.rounded(latitude))),
            .init(name: "longitude", value: String(Self.rounded(longitude))),
            .init(name: "current", value: "temperature_2m,weather_code,is_day"),
            .init(name: "hourly", value: "temperature_2m,weather_code,precipitation_probability,is_day"),
            .init(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"),
            .init(name: "forecast_days", value: "14"),
            .init(name: "timezone", value: "auto"),
        ]
        guard let url = parts.url else { return }
        status = .loading
        inFlight = Task { [weak self] in
            defer { self?.inFlight = nil }
            guard let data = try? await Self.session.data(from: url).0, !Task.isCancelled,
                  let decoded = WeatherDecoder.decode(data) else {
                self?.status = self?.snapshot == nil ? .failed : .ready
                return
            }
            self?.snapshot = decoded
            self?.status = .ready
        }
    }

    // MARK: CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            switch manager.authorizationStatus {
            case .authorized, .authorizedAlways:
                if self.snapshot == nil { self.status = .locating; manager.requestLocation() }
            case .notDetermined: self.status = .needsPermission
            default: self.status = .denied
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in
            self.fetch(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.status = self.snapshot == nil ? .failed : .ready }
    }
}
