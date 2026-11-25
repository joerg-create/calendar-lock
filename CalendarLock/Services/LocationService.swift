import CoreLocation
import Foundation

/// Finds the place for the weather from the device location, when the user
/// turned on "Ort automatisch". Only a rounded position (about 1 km) is kept
/// and sent to the weather service.
@MainActor
final class LocationService: NSObject, CLLocationManagerDelegate {
    static let shared = LocationService()

    private let manager = CLLocationManager()
    private var authorizationContinuation: CheckedContinuation<Void, Never>?
    private var locationContinuation: CheckedContinuation<CLLocation?, Never>?

    /// A position this old is still good enough for the weather.
    static let maxAge: TimeInterval = 6 * 3600
    private nonisolated static let lastPlaceKey = "lastLocatedPlace.v1"

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    var isAuthorized: Bool {
        let status = manager.authorizationStatus
        return status == .authorizedWhenInUse || status == .authorizedAlways
    }

    var isDenied: Bool {
        let status = manager.authorizationStatus
        return status == .denied || status == .restricted
    }

    /// The place where the device is now, named after the town.
    ///
    /// - Parameter askForPermission: Shows the system prompt when the user was
    ///   not asked yet. Only the app does this, never the Shortcuts action.
    /// - Returns: The current place, or the last one found when no fresh
    ///   position is available, or nil.
    func currentPlace(askForPermission: Bool, timeout: TimeInterval = 6) async -> WeatherLocation? {
        if manager.authorizationStatus == .notDetermined && askForPermission {
            await withCheckedContinuation { continuation in
                authorizationContinuation = continuation
                manager.requestWhenInUseAuthorization()
            }
        }
        guard isAuthorized else { return Self.lastPlace }

        var location = await requestLocation(timeout: timeout)
        if location == nil, let cached = manager.location, -cached.timestamp.timeIntervalSinceNow < Self.maxAge {
            location = cached
        }
        guard let location else { return Self.lastPlace }

        let latitude = Self.rounded(location.coordinate.latitude)
        let longitude = Self.rounded(location.coordinate.longitude)
        // Same spot as last time: keep the known name instead of asking again.
        if let last = Self.lastPlace, last.latitude == latitude, last.longitude == longitude {
            return last
        }
        let name = await placeName(for: location) ?? Self.lastPlace?.name ?? "Aktueller Ort"
        let place = WeatherLocation(latitude: latitude, longitude: longitude, name: name)
        Self.lastPlace = place
        return place
    }

    /// Two decimals, about 1 km. Enough for the weather, and the same value
    /// for nearby positions, so the forecast cache keeps working.
    nonisolated static func rounded(_ degrees: Double) -> Double {
        (degrees * 100).rounded() / 100
    }

    /// The last place found from the location, for when no fresh position is available.
    nonisolated static var lastPlace: WeatherLocation? {
        get {
            guard let data = UserDefaults.standard.data(forKey: lastPlaceKey) else { return nil }
            return try? JSONDecoder().decode(WeatherLocation.self, from: data)
        }
        set {
            let data = newValue.flatMap { try? JSONEncoder().encode($0) }
            UserDefaults.standard.set(data, forKey: lastPlaceKey)
        }
    }

    // MARK: Private

    private func requestLocation(timeout: TimeInterval) async -> CLLocation? {
        guard locationContinuation == nil else { return nil }
        return await withCheckedContinuation { continuation in
            locationContinuation = continuation
            manager.requestLocation()
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(timeout))
                self?.finishLocation(nil)
            }
        }
    }

    private func finishLocation(_ location: CLLocation?) {
        locationContinuation?.resume(returning: location)
        locationContinuation = nil
    }

    private func placeName(for location: CLLocation) async -> String? {
        let placemark = try? await CLGeocoder().reverseGeocodeLocation(location).first
        return placemark?.locality ?? placemark?.subAdministrativeArea ?? placemark?.name
    }

    // MARK: CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        guard status != .notDetermined else { return }
        Task { @MainActor in
            authorizationContinuation?.resume()
            authorizationContinuation = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let location = locations.last
        Task { @MainActor in finishLocation(location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in finishLocation(nil) }
    }
}
