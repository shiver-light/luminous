package app.luminous.core.archive

import app.luminous.models.LightPeriod
import java.time.Instant
import java.time.ZoneId

object LightPeriodClassifier {
    fun fromLocalTime(instant: Instant, zoneId: ZoneId = ZoneId.systemDefault()): LightPeriod {
        val hour = instant.atZone(zoneId).hour
        return when (hour) {
            in 0..4, in 21..23 -> LightPeriod.NIGHT
            5 -> LightPeriod.DAWN
            6 -> LightPeriod.BLUE_HOUR
            7, 17 -> LightPeriod.GOLDEN_HOUR
            in 8..10 -> LightPeriod.MORNING
            in 11..13 -> LightPeriod.NOON
            in 14..16 -> LightPeriod.DAYLIGHT
            18, 19 -> LightPeriod.DUSK
            else -> LightPeriod.NIGHT
        }
    }
}
