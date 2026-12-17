import CoreLocation
import Foundation

struct TemperatureReading: Equatable, Sendable {
    let celsius: Double?
    let source: TemperatureSource
    let isSouthernHemisphere: Bool
}

/// Non-blocking temperature provider for iOS.
/// In `.natural` mode, prefers fresh/cached weather temperature and falls back to offline simulation.
final class TemperatureProvider: @unchecked Sendable {
    static let shared = TemperatureProvider()

    private let lock = NSLock()
    private var cachedWeatherTempCelsius: Double?
    private var cachedWeatherTimestamp: Date?
    private let cacheTTL: TimeInterval = 3 * 60 * 60

    func updateWeatherCache(celsius: Double?, now: Date = Date()) {
        guard let celsius, celsius.isFinite else { return }
        lock.lock()
        cachedWeatherTempCelsius = (celsius * 10.0).rounded() / 10.0
        cachedWeatherTimestamp = now
        lock.unlock()
    }

    func resolveTemperature(
        mode: SeasonalDevelopmentMode,
        now: Date = Date(),
        timeZone: TimeZone = .current,
        freshWeatherCelsius: Double? = nil,
        location: CLLocation? = nil
    ) -> TemperatureReading {
        let isSouthern = (location?.coordinate.latitude ?? 0.0) < 0.0

        if mode == .standard {
            return TemperatureReading(
                celsius: nil,
                source: .standard,
                isSouthernHemisphere: isSouthern
            )
        }

        if mode == .natural {
            if let fresh = freshWeatherCelsius, fresh.isFinite {
                let rounded = (fresh * 10.0).rounded() / 10.0
                updateWeatherCache(celsius: rounded, now: now)
                return TemperatureReading(
                    celsius: rounded,
                    source: .actual,
                    isSouthernHemisphere: isSouthern
                )
            }

            lock.lock()
            let cached = cachedWeatherTempCelsius
            let cachedAt = cachedWeatherTimestamp
            lock.unlock()

            if let cached, let cachedAt, now.timeIntervalSince(cachedAt) >= 0, now.timeIntervalSince(cachedAt) <= cacheTTL {
                return TemperatureReading(
                    celsius: cached,
                    source: .actual,
                    isSouthernHemisphere: isSouthern
                )
            }
        }

        let simulated = SeasonalTemperatureSimulator.simulateCelsius(
            date: now,
            timeZone: timeZone,
            isSouthernHemisphere: isSouthern
        )
        return TemperatureReading(
            celsius: simulated,
            source: .simulated,
            isSouthernHemisphere: isSouthern
        )
    }
}
