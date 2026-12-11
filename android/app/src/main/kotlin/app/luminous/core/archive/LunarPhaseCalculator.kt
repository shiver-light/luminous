package app.luminous.core.archive

import app.luminous.models.LunarMetadata
import app.luminous.models.LunarPhaseType
import java.time.Instant
import kotlin.math.PI
import kotlin.math.cos

object LunarPhaseCalculator {
    // Reference New Moon: 2000-01-06 18:14 UTC
    private const val REFERENCE_NEW_MOON_SECONDS = 947182440.0
    private const val SYNODIC_MONTH_DAYS = 29.53058867

    fun calculate(instant: Instant): LunarMetadata {
        val seconds = instant.epochSecond + instant.nano / 1_000_000_000.0
        val daysSinceRef = (seconds - REFERENCE_NEW_MOON_SECONDS) / 86400.0
        var age = daysSinceRef % SYNODIC_MONTH_DAYS
        if (age < 0.0) age += SYNODIC_MONTH_DAYS

        val phaseRatio = age / SYNODIC_MONTH_DAYS
        val illumination = (1.0 - cos(2.0 * PI * phaseRatio)) / 2.0 * 100.0
        val phase = classifyPhase(phaseRatio)

        return LunarMetadata(
            phase = phase,
            illuminationPercent = illumination,
            lunarAgeDays = age,
            calculationVersion = 1,
        )
    }

    fun classifyPhase(ratio: Double): LunarPhaseType {
        val r = ((ratio % 1.0) + 1.0) % 1.0
        return when {
            r < 0.035 || r >= 0.965 -> LunarPhaseType.NEW_MOON
            r < 0.215 -> LunarPhaseType.WAXING_CRESCENT
            r < 0.285 -> LunarPhaseType.FIRST_QUARTER
            r < 0.465 -> LunarPhaseType.WAXING_GIBBOUS
            r < 0.535 -> LunarPhaseType.FULL_MOON
            r < 0.715 -> LunarPhaseType.WANING_GIBBOUS
            r < 0.785 -> LunarPhaseType.LAST_QUARTER
            else -> LunarPhaseType.WANING_CRESCENT
        }
    }
}
