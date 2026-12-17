package app.luminous.core.seasonal

import android.location.Location
import java.time.ZoneId
import kotlin.math.roundToInt

data class TemperatureReading(
    val celsius: Double?,
    val source: TemperatureSource,
    val isSouthernHemisphere: Boolean = false,
)

/**
 * Resolves development temperature without blocking camera startup or shutter capture.
 * In NATURAL mode, uses cached/fresh weather temperature when available and degrades to offline simulation.
 */
object TemperatureProvider {
    @Volatile
    private var cachedWeatherTempCelsius: Double? = null

    @Volatile
    private var cachedWeatherTimestampMillis: Long = 0L

    private const val WEATHER_CACHE_TTL_MILLIS = 3 * 60 * 60 * 1000L

    fun updateWeatherCache(celsius: Double?, nowMillis: Long) {
        if (celsius != null && celsius.isFinite()) {
            cachedWeatherTempCelsius = (celsius * 10.0).roundToInt() / 10.0
            cachedWeatherTimestampMillis = nowMillis
        }
    }

    fun resolveTemperature(
        mode: SeasonalDevelopmentMode,
        nowMillis: Long,
        zoneId: ZoneId,
        freshWeatherCelsius: Double? = null,
        location: Location? = null,
    ): TemperatureReading {
        val isSouthern = (location?.latitude ?: 0.0) < 0.0

        if (mode == SeasonalDevelopmentMode.STANDARD) {
            return TemperatureReading(
                celsius = null,
                source = TemperatureSource.STANDARD,
                isSouthernHemisphere = isSouthern,
            )
        }

        if (mode == SeasonalDevelopmentMode.NATURAL) {
            val validFresh = freshWeatherCelsius?.takeIf { it.isFinite() }?.let {
                (it * 10.0).roundToInt() / 10.0
            }
            if (validFresh != null) {
                updateWeatherCache(validFresh, nowMillis)
                return TemperatureReading(
                    celsius = validFresh,
                    source = TemperatureSource.ACTUAL,
                    isSouthernHemisphere = isSouthern,
                )
            }

            val cached = cachedWeatherTempCelsius
            if (cached != null && (nowMillis - cachedWeatherTimestampMillis) in 0..WEATHER_CACHE_TTL_MILLIS) {
                return TemperatureReading(
                    celsius = cached,
                    source = TemperatureSource.ACTUAL,
                    isSouthernHemisphere = isSouthern,
                )
            }
        }

        val simulated = SeasonalTemperatureSimulator.simulateCelsius(
            epochMillis = nowMillis,
            zoneId = zoneId,
            isSouthernHemisphere = isSouthern,
        )
        return TemperatureReading(
            celsius = simulated,
            source = TemperatureSource.SIMULATED,
            isSouthernHemisphere = isSouthern,
        )
    }
}
