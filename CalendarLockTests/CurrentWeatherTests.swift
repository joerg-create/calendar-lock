import XCTest
@testable import CalendarLock

final class CurrentWeatherTests: XCTestCase {
    private let fetchedAt = Date(timeIntervalSince1970: 1_800_000_000)

    func testParsesCurrentBlock() throws {
        let json = """
        {"current":{"time":"2026-11-25T20:15","interval":900,"temperature_2m":6.6,"weather_code":61},
         "daily":{"time":["2026-11-25"],"weather_code":[61],"temperature_2m_max":[8.0],"temperature_2m_min":[3.1]}}
        """
        let current = try XCTUnwrap(WeatherService.parseCurrent(Data(json.utf8), fetchedAt: fetchedAt))
        XCTAssertEqual(current.temperature, 6.6)
        XCTAssertEqual(current.code, 61)
        XCTAssertEqual(current.fetchedAt, fetchedAt)
        XCTAssertEqual(current.symbolName, "cloud.rain.fill")
        XCTAssertNil(current.isDay, "is_day was not in the response")
    }

    func testNightShowsTheMoonInsteadOfTheSun() throws {
        let json = #"{"current":{"temperature_2m":-0.3,"weather_code":1,"is_day":0}}"#
        let night = try XCTUnwrap(WeatherService.parseCurrent(Data(json.utf8), fetchedAt: fetchedAt))
        XCTAssertEqual(night.isDay, false)
        XCTAssertEqual(night.symbolName, "moon.stars.fill")
        XCTAssertEqual(CurrentWeather(temperature: 5, code: 2, fetchedAt: fetchedAt, isDay: false).symbolName, "cloud.moon.fill")
        XCTAssertEqual(CurrentWeather(temperature: 5, code: 61, fetchedAt: fetchedAt, isDay: false).symbolName, "cloud.rain.fill")
        XCTAssertEqual(CurrentWeather(temperature: 5, code: 0, fetchedAt: fetchedAt, isDay: true).symbolName, "sun.max.fill")
    }

    func testMissingOrIncompleteCurrentBlockGivesNil() {
        let noCurrent = #"{"daily":{"time":[],"weather_code":[],"temperature_2m_max":[],"temperature_2m_min":[]}}"#
        XCTAssertNil(WeatherService.parseCurrent(Data(noCurrent.utf8), fetchedAt: fetchedAt))
        let noTemperature = #"{"current":{"time":"2026-11-25T20:15","temperature_2m":null,"weather_code":3}}"#
        XCTAssertNil(WeatherService.parseCurrent(Data(noTemperature.utf8), fetchedAt: fetchedAt))
    }

    func testCurrentIsOnlyShownWhileFresh() {
        let current = CurrentWeather(temperature: 5, code: 0, fetchedAt: fetchedAt)
        XCTAssertTrue(current.isFresh(at: fetchedAt))
        XCTAssertTrue(current.isFresh(at: fetchedAt.addingTimeInterval(2.5 * 3600)))
        XCTAssertFalse(current.isFresh(at: fetchedAt.addingTimeInterval(3.5 * 3600)))
        XCTAssertFalse(current.isFresh(at: fetchedAt.addingTimeInterval(-3600)), "A value from the future is not trusted")
    }

    func testCacheSavedBeforeCurrentWeatherStillDecodes() throws {
        let old = """
        {"location":{"latitude":53.55,"longitude":9.99,"name":"Hamburg"},"fetchedAt":800000000,
         "days":[{"date":800000000,"code":3,"high":9,"low":2}]}
        """
        let cache = try JSONDecoder().decode(ForecastCache.self, from: Data(old.utf8))
        XCTAssertNil(cache.current)
        XCTAssertEqual(cache.days.count, 1)
    }

    func testCurrentTemperatureIsOnByDefaultAndForOldSettings() throws {
        XCTAssertTrue(WallpaperSettings().showCurrentTemperature)
        let old = try JSONDecoder().decode(WallpaperSettings.self, from: Data(#"{"showWeather":true}"#.utf8))
        XCTAssertTrue(old.showCurrentTemperature)
        let off = try JSONDecoder().decode(WallpaperSettings.self, from: Data(#"{"showCurrentTemperature":false}"#.utf8))
        XCTAssertFalse(off.showCurrentTemperature)
    }

    func testPlaceNameIsShortenedForTheLine() {
        XCTAssertEqual(CurrentWeatherLine.shortName("Hamburg (Hamburg, DE)"), "Hamburg")
        XCTAssertEqual(CurrentWeatherLine.shortName("Köln"), "Köln")
    }
}

final class LocationPlaceTests: XCTestCase {
    func testPositionIsRoundedToAboutOneKilometer() {
        XCTAssertEqual(LocationService.rounded(53.551086), 53.55)
        XCTAssertEqual(LocationService.rounded(9.993682), 9.99)
        XCTAssertEqual(LocationService.rounded(-0.126), -0.13)
    }

    func testFollowingTheLocationIsOffByDefaultAndForOldSettings() throws {
        XCTAssertFalse(WallpaperSettings().weatherFollowsLocation)
        let old = try JSONDecoder().decode(WallpaperSettings.self, from: Data(#"{"showWeather":true}"#.utf8))
        XCTAssertFalse(old.weatherFollowsLocation)
        let on = try JSONDecoder().decode(WallpaperSettings.self, from: Data(#"{"weatherFollowsLocation":true}"#.utf8))
        XCTAssertTrue(on.weatherFollowsLocation)
    }
}
