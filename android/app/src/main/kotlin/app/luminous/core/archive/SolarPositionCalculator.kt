package app.luminous.core.archive

import app.luminous.models.LightPeriod
import app.luminous.models.SolarMetadata
import java.time.Instant
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.ZonedDateTime
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.acos
import kotlin.math.asin
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.tan

object SolarPositionCalculator {
    private const val DEG_TO_RAD = PI / 180.0
    private const val RAD_TO_DEG = 180.0 / PI

    fun calculate(
        instant: Instant,
        latitude: Double,
        longitude: Double,
        zoneId: ZoneId = ZoneId.systemDefault(),
    ): SolarMetadata {
        val jd = julianDay(instant)
        val (azimuth, elevation) = solarPosition(julianDay = jd, latitude = latitude, longitude = longitude)

        val zoned = ZonedDateTime.ofInstant(instant, zoneId)
        val noonEstimate = zoned.toLocalDate().atStartOfDay(zoneId).plusHours(12).toInstant()
        val (sunrise, sunset, solarNoon) = sunriseSunsetNoon(
            aroundNoon = noonEstimate,
            latitude = latitude,
            longitude = longitude,
        )

        val isMorning = if (solarNoon != null) {
            instant.isBefore(solarNoon)
        } else {
            zoned.hour < 12
        }

        val period = classifyLightPeriod(
            elevation = elevation,
            instant = instant,
            solarNoon = solarNoon,
            isMorning = isMorning,
        )

        val minutesToEvent = when {
            sunrise != null && instant.isBefore(sunrise) -> {
                ((sunrise.toEpochMilli() - instant.toEpochMilli()) / 60000.0).roundToInt()
            }
            sunset != null && !instant.isAfter(sunset) -> {
                ((sunset.toEpochMilli() - instant.toEpochMilli()) / 60000.0).roundToInt()
            }
            else -> null
        }

        return SolarMetadata(
            azimuthDegrees = azimuth,
            elevationDegrees = elevation,
            sunriseEpochMillis = sunrise?.toEpochMilli(),
            sunsetEpochMillis = sunset?.toEpochMilli(),
            solarNoonEpochMillis = solarNoon?.toEpochMilli(),
            lightPeriod = period,
            minutesToSunriseOrSunset = minutesToEvent,
            calculationVersion = 1,
            isCalculatedOnly = true,
        )
    }

    fun dailyTrajectory(
        instant: Instant,
        latitude: Double,
        longitude: Double,
        zoneId: ZoneId = ZoneId.systemDefault(),
        samples: Int = 25,
    ): List<Pair<Double, Double>> {
        val start = ZonedDateTime.ofInstant(instant, zoneId).toLocalDate().atStartOfDay(zoneId).toInstant()
        val count = maxOf(samples, 2)
        return (0 until count).map { index ->
            val fraction = index.toDouble() / (count - 1).toDouble()
            val sampleInstant = start.plusMillis((fraction * 86_400_000.0).toLong())
            val (_, elevation) = solarPosition(
                julianDay = julianDay(sampleInstant),
                latitude = latitude,
                longitude = longitude,
            )
            fraction to elevation
        }
    }

    fun classifyLightPeriod(
        elevation: Double,
        instant: Instant,
        solarNoon: Instant?,
        isMorning: Boolean,
    ): LightPeriod {
        if (elevation < -18.0) return LightPeriod.NIGHT
        if (elevation < -6.0) return if (isMorning) LightPeriod.DAWN else LightPeriod.DUSK
        if (elevation < -4.0) return LightPeriod.BLUE_HOUR
        if (elevation <= 6.0) return LightPeriod.GOLDEN_HOUR
        if (solarNoon != null && abs(instant.epochSecond - solarNoon.epochSecond) <= 1800L) {
            return LightPeriod.NOON
        }
        return if (isMorning) LightPeriod.MORNING else LightPeriod.DAYLIGHT
    }

    private fun julianDay(instant: Instant): Double =
        (instant.toEpochMilli() / 1000.0) / 86400.0 + 2440587.5

    private fun solarDeclinationAndEqTime(julianDay: Double): Pair<Double, Double> {
        val t = (julianDay - 2451545.0) / 36525.0
        val l0 = (280.46646 + t * (36000.76983 + t * 0.0003032)) % 360.0
        val m = 357.52911 + t * (35999.05029 - 0.0001537 * t)
        val e = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)

        val mRad = m * DEG_TO_RAD
        val c = sin(mRad) * (1.914602 - t * (0.004817 + 0.000014 * t)) +
            sin(2 * mRad) * (0.019993 - 0.000101 * t) +
            sin(3 * mRad) * 0.000289

        val trueLong = l0 + c
        val omega = 125.04 - 1934.136 * t
        val lambda = trueLong - 0.00569 - 0.00478 * sin(omega * DEG_TO_RAD)

        val obliq0 = 23.0 + (26.0 + (21.448 - t * (46.8150 + t * (0.00059 - t * 0.001813))) / 60.0) / 60.0
        val obliqCorr = obliq0 + 0.00256 * cos(omega * DEG_TO_RAD)
        val obliqRad = obliqCorr * DEG_TO_RAD

        val declRad = asin(sin(obliqRad) * sin(lambda * DEG_TO_RAD))
        val y = tan(obliqRad / 2.0) * tan(obliqRad / 2.0)
        val l0Rad = l0 * DEG_TO_RAD
        val eqTime = 4.0 * RAD_TO_DEG * (
            y * sin(2 * l0Rad) -
                2.0 * e * sin(mRad) +
                4.0 * e * y * sin(mRad) * cos(2 * l0Rad) -
                0.5 * y * y * sin(4 * l0Rad) -
                1.25 * e * e * sin(2 * mRad)
            )
        return declRad to eqTime
    }

    private fun solarPosition(
        julianDay: Double,
        latitude: Double,
        longitude: Double,
    ): Pair<Double, Double> {
        val (declRad, eqTime) = solarDeclinationAndEqTime(julianDay)
        val fracDay = (julianDay + 0.5) % 1.0
        val utcMinutes = fracDay * 1440.0
        val trueSolarTime = (utcMinutes + eqTime + 4.0 * longitude) % 1440.0
        val normalizedTST = if (trueSolarTime < 0.0) trueSolarTime + 1440.0 else trueSolarTime
        val hourAngleDeg = normalizedTST / 4.0 - 180.0
        val hourAngleRad = hourAngleDeg * DEG_TO_RAD

        val latRad = latitude * DEG_TO_RAD
        val cosZenith = (sin(latRad) * sin(declRad) + cos(latRad) * cos(declRad) * cos(hourAngleRad)).coerceIn(-1.0, 1.0)
        val zenithRad = acos(cosZenith)
        val elevation = 90.0 - zenithRad * RAD_TO_DEG

        var azimuth = 180.0
        val sinZenith = sin(zenithRad)
        if (abs(sinZenith) > 1e-6 && abs(cos(latRad)) > 1e-6) {
            val cosAz = ((sin(latRad) * cosZenith - sin(declRad)) / (cos(latRad) * sinZenith)).coerceIn(-1.0, 1.0)
            val azDeg = acos(cosAz) * RAD_TO_DEG
            azimuth = if (hourAngleDeg > 0) {
                (azDeg + 180.0) % 360.0
            } else {
                (540.0 - azDeg) % 360.0
            }
        }
        return azimuth to elevation
    }

    private fun sunriseSunsetNoon(
        aroundNoon: Instant,
        latitude: Double,
        longitude: Double,
    ): Triple<Instant?, Instant?, Instant?> {
        val jd = julianDay(aroundNoon)
        val (declRad, eqTime) = solarDeclinationAndEqTime(jd)
        val noonUtcMinutes = 720.0 - 4.0 * longitude - eqTime
        val utcDayStart = ZonedDateTime.ofInstant(aroundNoon, ZoneOffset.UTC)
            .toLocalDate()
            .atStartOfDay(ZoneOffset.UTC)
            .toInstant()
        val solarNoon = utcDayStart.plusMillis((noonUtcMinutes * 60_000.0).toLong())

        val latRad = latitude * DEG_TO_RAD
        val cosHA = (cos(90.833 * DEG_TO_RAD) / (cos(latRad) * cos(declRad))) - tan(latRad) * tan(declRad)
        if (cosHA < -1.0 || cosHA > 1.0) {
            // Polar day or polar night: no sunrise/sunset
            return Triple(null, null, solarNoon)
        }
        val haDeg = acos(cosHA) * RAD_TO_DEG
        val sunriseMinutes = 720.0 - 4.0 * (longitude + haDeg) - eqTime
        val sunsetMinutes = 720.0 - 4.0 * (longitude - haDeg) - eqTime
        return Triple(
            utcDayStart.plusMillis((sunriseMinutes * 60_000.0).toLong()),
            utcDayStart.plusMillis((sunsetMinutes * 60_000.0).toLong()),
            solarNoon,
        )
    }
}
