import CoreLocation
import Foundation
#if canImport(WeatherKit)
import WeatherKit
#endif

enum WeatherMetadataService {
    static func fetchWeather(for location: CLLocation) async -> WeatherMetadata {
        #if canImport(WeatherKit)
        do {
            let weather = try await WeatherService.shared.weather(for: location)
            let current = weather.currentWeather
            let tempC = current.temperature.converted(to: .celsius).value
            TemperatureProvider.shared.updateWeatherCache(celsius: tempC)
            return WeatherMetadata(
                status: .available,
                condition: current.condition.description,
                symbolName: current.symbolName,
                temperatureCelsius: tempC,
                apparentTemperatureCelsius: current.apparentTemperature.converted(to: .celsius).value,
                humidityPercent: current.humidity * 100.0,
                windSpeedMetersPerSecond: current.wind.speed.converted(to: .metersPerSecond).value,
                windDirection: current.wind.compassDirection.description,
                observationTime: current.date,
                fetchedAt: Date(),
                source: "Apple Weather"
            )
        } catch {
            // WeatherKit requires developer capability & entitlement; never fabricate data on failure.
            return WeatherMetadata(
                status: .unavailable,
                condition: nil,
                symbolName: nil,
                temperatureCelsius: nil,
                apparentTemperatureCelsius: nil,
                humidityPercent: nil,
                windSpeedMetersPerSecond: nil,
                windDirection: nil,
                observationTime: nil,
                fetchedAt: Date(),
                source: "Apple Weather"
            )
        }
        #else
        return WeatherMetadata(status: .unavailable)
        #endif
    }
}
