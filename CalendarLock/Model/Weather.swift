import Foundation

/// A saved place for the weather forecast.
struct WeatherLocation: Codable, Hashable {
    var latitude: Double
    var longitude: Double
    var name: String
}

/// One day of the forecast.
struct DailyForecast: Codable, Hashable, Identifiable {
    var date: Date
    /// WMO weather interpretation code, see https://open-meteo.com/en/docs
    var code: Int
    var high: Double
    var low: Double

    var id: Date { date }

    /// SF Symbol for the weather code.
    var symbolName: String { Self.symbolName(for: code) }

    /// SF Symbol for a WMO weather code.
    static func symbolName(for code: Int) -> String {
        switch code {
        case 0: "sun.max.fill"
        case 1: "sun.min.fill"
        case 2: "cloud.sun.fill"
        case 3: "cloud.fill"
        case 45, 48: "cloud.fog.fill"
        case 51, 53, 55, 56, 57: "cloud.drizzle.fill"
        case 61, 63, 66, 80, 81: "cloud.rain.fill"
        case 65, 67, 82: "cloud.heavyrain.fill"
        case 71, 73, 75, 77, 85, 86: "cloud.snow.fill"
        case 95, 96, 99: "cloud.bolt.rain.fill"
        default: "cloud.fill"
        }
    }
}

/// The weather right now, as reported with the forecast.
struct CurrentWeather: Codable, Hashable {
    var temperature: Double
    /// WMO weather interpretation code.
    var code: Int
    /// When it was downloaded.
    var fetchedAt: Date
    /// False at night. Missing in older caches, which then count as day.
    var isDay: Bool? = nil

    /// The day symbol, or a moon instead of the sun at night.
    var symbolName: String {
        guard isDay == false else { return DailyForecast.symbolName(for: code) }
        switch code {
        case 0, 1: return "moon.stars.fill"
        case 2: return "cloud.moon.fill"
        default: return DailyForecast.symbolName(for: code)
        }
    }

    /// How long the current temperature is shown after it was downloaded.
    /// Older values say little about "now".
    static let showFor: TimeInterval = 3 * 3600

    func isFresh(at date: Date) -> Bool {
        let age = date.timeIntervalSince(fetchedAt)
        return age >= -60 && age < Self.showFor
    }
}

/// The last downloaded forecast, kept so the wallpaper still shows weather
/// when the morning automation runs without a network connection.
struct ForecastCache: Codable, Hashable {
    var location: WeatherLocation
    var fetchedAt: Date
    var days: [DailyForecast]
    /// Missing in caches saved before the current temperature was added.
    var current: CurrentWeather?

    private static let storageKey = "forecastCache.v1"

    static func load(from defaults: UserDefaults = .standard) -> ForecastCache? {
        guard let data = defaults.data(forKey: storageKey) else { return nil }
        return try? JSONDecoder().decode(ForecastCache.self, from: data)
    }

    func save(to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }

    /// The days from `today` on, at most `count`. Empty when nothing usable is cached.
    func days(from today: Date, count: Int, calendar: Calendar = .current) -> [DailyForecast] {
        let start = calendar.startOfDay(for: today)
        return Array(days.filter { $0.date >= start }.prefix(count))
    }
}
