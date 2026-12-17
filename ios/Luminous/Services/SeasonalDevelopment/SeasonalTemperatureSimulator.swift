import Foundation

/// Offline seasonal temperature simulator matching Android SeasonalTemperatureSimulator
/// and shared/config/seasonal_development.json.
enum SeasonalTemperatureSimulator {
    private static let northernMonthlyAnchors: [Double] = [
        -2.0, // Jan
         2.0, // Feb
        10.0, // Mar
        17.0, // Apr
        23.0, // May
        28.0, // Jun
        33.0, // Jul
        31.0, // Aug
        25.0, // Sep
        18.0, // Oct
         9.0, // Nov
         1.0, // Dec
    ]

    private static let hourlyAnchors: [(Double, Double)] = [
        (0.0, -2.0),
        (5.0, -4.0),
        (8.0, -2.0),
        (12.0, 2.0),
        (15.0, 4.0),
        (18.0, 1.0),
        (21.0, -1.0),
        (24.0, -2.0),
    ]

    static func simulateCelsius(
        date: Date,
        timeZone: TimeZone = .current,
        isSouthernHemisphere: Bool = false
    ) -> Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let year = comps.year ?? 2026
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        let hour = Double(comps.hour ?? 12)
        let minute = Double(comps.minute ?? 0)
        let second = Double(comps.second ?? 0)
        let fractionalHour = hour + minute / 60.0 + second / 3600.0

        let seasonalBase = seasonalBaseTemperature(
            year: year,
            month: month,
            day: day,
            calendar: calendar,
            isSouthernHemisphere: isSouthernHemisphere
        )
        let dailyVar = smoothDailyVariation(
            year: year,
            month: month,
            day: day,
            fractionalHour: fractionalHour,
            calendar: calendar
        )
        let hourlyVar = hourlyOffset(fractionalHour: fractionalHour)

        let total = seasonalBase + dailyVar + hourlyVar
        return (total * 10.0).rounded() / 10.0
    }

    static func seasonalBaseTemperature(
        year: Int,
        month: Int,
        day: Int,
        calendar: Calendar,
        isSouthernHemisphere: Bool
    ) -> Double {
        let currentDate = calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? Date()
        let anchorDate = calendar.date(from: DateComponents(year: year, month: month, day: 15)) ?? currentDate

        let prevAnchor: Date
        let nextAnchor: Date
        if day >= 15 {
            prevAnchor = anchorDate
            nextAnchor = calendar.date(byAdding: .month, value: 1, to: anchorDate) ?? anchorDate
        } else {
            prevAnchor = calendar.date(byAdding: .month, value: -1, to: anchorDate) ?? anchorDate
            nextAnchor = anchorDate
        }

        let totalDays = max(1, calendar.dateComponents([.day], from: prevAnchor, to: nextAnchor).day ?? 30)
        let elapsedDays = min(totalDays, max(0, calendar.dateComponents([.day], from: prevAnchor, to: currentDate).day ?? 0))
        let t = Double(elapsedDays) / Double(totalDays)

        let prevMonth = calendar.component(.month, from: prevAnchor)
        let nextMonth = calendar.component(.month, from: nextAnchor)
        let prevTemp = monthlyAnchorTemp(month: prevMonth, isSouthernHemisphere: isSouthernHemisphere)
        let nextTemp = monthlyAnchorTemp(month: nextMonth, isSouthernHemisphere: isSouthernHemisphere)
        return lerp(prevTemp, nextTemp, t)
    }

    static func smoothDailyVariation(
        year: Int,
        month: Int,
        day: Int,
        fractionalHour: Double,
        calendar: Calendar
    ) -> Double {
        let currentDate = calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? Date()
        let nextDate = calendar.date(byAdding: .day, value: 1, to: currentDate) ?? currentDate
        let prevDate = calendar.date(byAdding: .day, value: -1, to: currentDate) ?? currentDate

        let todayDelta = dailyDelta(for: currentDate, calendar: calendar)
        let nextDelta = dailyDelta(for: nextDate, calendar: calendar)
        let prevDelta = dailyDelta(for: prevDate, calendar: calendar)

        if fractionalHour < 2.0 {
            let t = 0.5 + fractionalHour / 4.0
            return lerp(prevDelta, todayDelta, t)
        } else if fractionalHour > 22.0 {
            let t = (fractionalHour - 22.0) / 4.0
            return lerp(todayDelta, nextDelta, t)
        } else {
            return todayDelta
        }
    }

    static func dailyDelta(for date: Date, calendar: Calendar) -> Double {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let key = String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
        let seed = SeasonalSplitMix64.deterministicSeed(from: key)
        var prng = SeasonalSplitMix64(seed: seed)
        return prng.nextInRange(-3.0, 3.0)
    }

    static func hourlyOffset(fractionalHour: Double) -> Double {
        let h = min(24.0, max(0.0, fractionalHour))
        for i in 0..<(hourlyAnchors.count - 1) {
            let (h0, v0) = hourlyAnchors[i]
            let (h1, v1) = hourlyAnchors[i + 1]
            if h <= h1 {
                let t = min(1.0, max(0.0, (h - h0) / (h1 - h0)))
                let smoothT = t * t * (3.0 - 2.0 * t)
                return lerp(v0, v1, smoothT)
            }
        }
        return hourlyAnchors.last?.1 ?? -2.0
    }

    private static func monthlyAnchorTemp(month: Int, isSouthernHemisphere: Bool) -> Double {
        let zeroBased = min(11, max(0, month - 1))
        let idx = isSouthernHemisphere ? (zeroBased + 6) % 12 : zeroBased
        return northernMonthlyAnchors[idx]
    }

    private static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
        a + (b - a) * t
    }
}
