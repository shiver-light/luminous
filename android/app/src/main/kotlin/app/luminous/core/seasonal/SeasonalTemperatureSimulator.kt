package app.luminous.core.seasonal

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import kotlin.math.roundToInt

/**
 * Offline seasonal temperature simulator with smooth monthly, daily, and hourly interpolation.
 * Shared parameters match shared/config/seasonal_development.json.
 */
object SeasonalTemperatureSimulator {
    private val northernMonthlyAnchors = doubleArrayOf(
        -2.0, // Jan
        2.0,  // Feb
        10.0, // Mar
        17.0, // Apr
        23.0, // May
        28.0, // Jun
        33.0, // Jul
        31.0, // Aug
        25.0, // Sep
        18.0, // Oct
        9.0,  // Nov
        1.0,  // Dec
    )

    private val hourlyAnchors = listOf(
        0.0 to -2.0,
        5.0 to -4.0,
        8.0 to -2.0,
        12.0 to 2.0,
        15.0 to 4.0,
        18.0 to 1.0,
        21.0 to -1.0,
        24.0 to -2.0,
    )

    fun simulateCelsius(
        epochMillis: Long,
        zoneId: ZoneId,
        isSouthernHemisphere: Boolean = false,
    ): Double {
        val zdt = ZonedDateTime.ofInstant(Instant.ofEpochMilli(epochMillis), zoneId)
        val localDate = zdt.toLocalDate()
        val fractionalHour = zdt.hour + zdt.minute / 60.0 + zdt.second / 3600.0

        val seasonalBase = seasonalBaseTemperature(localDate, isSouthernHemisphere)
        val dailyVariation = smoothDailyVariation(localDate, fractionalHour)
        val hourlyVariation = hourlyOffset(fractionalHour)

        val total = seasonalBase + dailyVariation + hourlyVariation
        return (total * 10.0).roundToInt() / 10.0
    }

    internal fun seasonalBaseTemperature(
        date: LocalDate,
        isSouthernHemisphere: Boolean,
    ): Double {
        val anchorDay = 15
        val anchorDate = LocalDate.of(date.year, date.month, anchorDay)
        val (prevAnchor, nextAnchor) = if (date.dayOfMonth >= anchorDay) {
            anchorDate to anchorDate.plusMonths(1)
        } else {
            anchorDate.minusMonths(1) to anchorDate
        }

        val totalDays = java.time.temporal.ChronoUnit.DAYS.between(prevAnchor, nextAnchor).coerceAtLeast(1)
        val elapsedDays = java.time.temporal.ChronoUnit.DAYS.between(prevAnchor, date).coerceIn(0, totalDays)
        val t = elapsedDays.toDouble() / totalDays.toDouble()

        val prevTemp = monthlyAnchorTemp(prevAnchor.monthValue, isSouthernHemisphere)
        val nextTemp = monthlyAnchorTemp(nextAnchor.monthValue, isSouthernHemisphere)
        return lerp(prevTemp, nextTemp, t)
    }

    internal fun smoothDailyVariation(date: LocalDate, fractionalHour: Double): Double {
        val todayDelta = dailyDeltaForDate(date)
        val nextDayDelta = dailyDeltaForDate(date.plusDays(1))
        val prevDayDelta = dailyDeltaForDate(date.minusDays(1))

        // Crossfade 4 hours around midnight so temperature doesn't jump at 00:00.
        return when {
            fractionalHour < 2.0 -> {
                val t = 0.5 + fractionalHour / 4.0
                lerp(prevDayDelta, todayDelta, t)
            }
            fractionalHour > 22.0 -> {
                val t = (fractionalHour - 22.0) / 4.0
                lerp(todayDelta, nextDayDelta, t)
            }
            else -> todayDelta
        }
    }

    internal fun dailyDeltaForDate(date: LocalDate): Double {
        val key = "%04d-%02d-%02d".format(date.year, date.monthValue, date.dayOfMonth)
        val seed = SeasonalSplitMix64.deterministicSeedFromString(key)
        return SeasonalSplitMix64(seed).nextInRange(-3.0, 3.0)
    }

    internal fun hourlyOffset(fractionalHour: Double): Double {
        val h = fractionalHour.coerceIn(0.0, 24.0)
        for (i in 0 until hourlyAnchors.lastIndex) {
            val (h0, v0) = hourlyAnchors[i]
            val (h1, v1) = hourlyAnchors[i + 1]
            if (h <= h1) {
                val t = ((h - h0) / (h1 - h0)).coerceIn(0.0, 1.0)
                val smoothT = t * t * (3.0 - 2.0 * t)
                return lerp(v0, v1, smoothT)
            }
        }
        return hourlyAnchors.last().second
    }

    private fun monthlyAnchorTemp(monthValue: Int, isSouthernHemisphere: Boolean): Double {
        val zeroBased = (monthValue - 1).coerceIn(0, 11)
        val idx = if (isSouthernHemisphere) (zeroBased + 6) % 12 else zeroBased
        return northernMonthlyAnchors[idx]
    }

    private fun lerp(a: Double, b: Double, t: Double): Double = a + (b - a) * t
}
