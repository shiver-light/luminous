import Foundation

enum SolarPositionCalculator {
    private static let deg2rad = Double.pi / 180.0
    private static let rad2deg = 180.0 / Double.pi

    static func calculate(
        date: Date,
        latitude: Double,
        longitude: Double,
        timeZone: TimeZone = .current
    ) -> SolarMetadata {
        let jd = julianDay(from: date)
        let pos = solarPosition(julianDay: jd, latitude: latitude, longitude: longitude)

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let startOfDay = cal.startOfDay(for: date)
        let noonEstimate = startOfDay.addingTimeInterval(12 * 3600)
        let (sunrise, sunset, solarNoon) = sunriseSunsetNoon(
            around: noonEstimate,
            latitude: latitude,
            longitude: longitude
        )

        let isMorning: Bool
        if let solarNoon {
            isMorning = date < solarNoon
        } else {
            let hour = cal.component(.hour, from: date)
            isMorning = hour < 12
        }

        let period = classifyLightPeriod(
            elevation: pos.elevation,
            date: date,
            solarNoon: solarNoon,
            isMorning: isMorning
        )

        let minutesToEvent: Int?
        if let sunrise, date < sunrise {
            minutesToEvent = Int((sunrise.timeIntervalSince(date) / 60.0).rounded())
        } else if let sunset, date <= sunset {
            minutesToEvent = Int((sunset.timeIntervalSince(date) / 60.0).rounded())
        } else {
            minutesToEvent = nil
        }

        return SolarMetadata(
            azimuthDegrees: pos.azimuth,
            elevationDegrees: pos.elevation,
            sunrise: sunrise,
            sunset: sunset,
            solarNoon: solarNoon,
            lightPeriod: period,
            minutesToSunriseOrSunset: minutesToEvent,
            calculationVersion: 1,
            isCalculatedOnly: true
        )
    }

    static func dailyTrajectory(
        date: Date,
        latitude: Double,
        longitude: Double,
        timeZone: TimeZone = .current,
        samples: Int = 25
    ) -> [(hourFraction: Double, elevationDegrees: Double)] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let start = cal.startOfDay(for: date)
        let count = max(samples, 2)
        return (0..<count).map { index in
            let fraction = Double(index) / Double(count - 1)
            let sampleDate = start.addingTimeInterval(fraction * 86400.0)
            let pos = solarPosition(julianDay: julianDay(from: sampleDate), latitude: latitude, longitude: longitude)
            return (hourFraction: fraction, elevationDegrees: pos.elevation)
        }
    }

    static func classifyLightPeriod(
        elevation: Double,
        date: Date,
        solarNoon: Date?,
        isMorning: Bool
    ) -> LightPeriod {
        if elevation < -18.0 { return .night }
        if elevation < -6.0 { return isMorning ? .dawn : .dusk }
        if elevation < -4.0 { return .blueHour }
        if elevation <= 6.0 { return .goldenHour }
        if let solarNoon, abs(date.timeIntervalSince(solarNoon)) <= 1800.0 {
            return .noon
        }
        return isMorning ? .morning : .daylight
    }

    private static func julianDay(from date: Date) -> Double {
        date.timeIntervalSince1970 / 86400.0 + 2440587.5
    }

    private static func solarDeclinationAndEqTime(julianDay jd: Double) -> (declinationRad: Double, eqTimeMinutes: Double) {
        let t = (jd - 2451545.0) / 36525.0
        let l0 = (280.46646 + t * (36000.76983 + t * 0.0003032)).truncatingRemainder(dividingBy: 360.0)
        let m = 357.52911 + t * (35999.05029 - 0.0001537 * t)
        let e = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)

        let mRad = m * deg2rad
        let c = sin(mRad) * (1.914602 - t * (0.004817 + 0.000014 * t))
            + sin(2 * mRad) * (0.019993 - 0.000101 * t)
            + sin(3 * mRad) * 0.000289

        let trueLong = l0 + c
        let omega = 125.04 - 1934.136 * t
        let lambda = trueLong - 0.00569 - 0.00478 * sin(omega * deg2rad)

        let obliq0 = 23.0 + (26.0 + (21.448 - t * (46.8150 + t * (0.00059 - t * 0.001813))) / 60.0) / 60.0
        let obliqCorr = obliq0 + 0.00256 * cos(omega * deg2rad)
        let obliqRad = obliqCorr * deg2rad

        let declRad = asin(sin(obliqRad) * sin(lambda * deg2rad))
        let y = tan(obliqRad / 2.0) * tan(obliqRad / 2.0)
        let l0Rad = l0 * deg2rad
        let eqTime = 4.0 * rad2deg * (
            y * sin(2 * l0Rad)
            - 2.0 * e * sin(mRad)
            + 4.0 * e * y * sin(mRad) * cos(2 * l0Rad)
            - 0.5 * y * y * sin(4 * l0Rad)
            - 1.25 * e * e * sin(2 * mRad)
        )
        return (declRad, eqTime)
    }

    private static func solarPosition(julianDay jd: Double, latitude: Double, longitude: Double) -> (azimuth: Double, elevation: Double) {
        let (declRad, eqTime) = solarDeclinationAndEqTime(julianDay: jd)
        let fracDay = (jd + 0.5).truncatingRemainder(dividingBy: 1.0)
        let utcMinutes = fracDay * 1440.0
        let trueSolarTime = (utcMinutes + eqTime + 4.0 * longitude).truncatingRemainder(dividingBy: 1440.0)
        let normalizedTST = trueSolarTime < 0 ? trueSolarTime + 1440.0 : trueSolarTime
        let hourAngleDeg = normalizedTST / 4.0 - 180.0
        let hourAngleRad = hourAngleDeg * deg2rad

        let latRad = latitude * deg2rad
        let cosZenith = min(max(sin(latRad) * sin(declRad) + cos(latRad) * cos(declRad) * cos(hourAngleRad), -1.0), 1.0)
        let zenithRad = acos(cosZenith)
        let elevation = 90.0 - zenithRad * rad2deg

        var azimuth: Double = 180.0
        let sinZenith = sin(zenithRad)
        if abs(sinZenith) > 1e-6, abs(cos(latRad)) > 1e-6 {
            let cosAz = min(max((sin(latRad) * cosZenith - sin(declRad)) / (cos(latRad) * sinZenith), -1.0), 1.0)
            let azDeg = acos(cosAz) * rad2deg
            azimuth = hourAngleDeg > 0 ? (azDeg + 180.0).truncatingRemainder(dividingBy: 360.0) : (540.0 - azDeg).truncatingRemainder(dividingBy: 360.0)
        }
        return (azimuth, elevation)
    }

    private static func sunriseSunsetNoon(
        around noonDate: Date,
        latitude: Double,
        longitude: Double
    ) -> (sunrise: Date?, sunset: Date?, solarNoon: Date?) {
        let jd = julianDay(from: noonDate)
        let (declRad, eqTime) = solarDeclinationAndEqTime(julianDay: jd)
        let noonUTCMinutes = 720.0 - 4.0 * longitude - eqTime
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let utcDayStart = cal.startOfDay(for: noonDate)
        let solarNoon = utcDayStart.addingTimeInterval(noonUTCMinutes * 60.0)

        let latRad = latitude * deg2rad
        let cosHA = (cos(90.833 * deg2rad) / (cos(latRad) * cos(declRad))) - tan(latRad) * tan(declRad)
        guard cosHA >= -1.0, cosHA <= 1.0 else {
            // Polar day or polar night: no sunrise/sunset
            return (nil, nil, solarNoon)
        }
        let haDeg = acos(cosHA) * rad2deg
        let sunriseMinutes = 720.0 - 4.0 * (longitude + haDeg) - eqTime
        let sunsetMinutes = 720.0 - 4.0 * (longitude - haDeg) - eqTime
        return (
            utcDayStart.addingTimeInterval(sunriseMinutes * 60.0),
            utcDayStart.addingTimeInterval(sunsetMinutes * 60.0),
            solarNoon
        )
    }
}
