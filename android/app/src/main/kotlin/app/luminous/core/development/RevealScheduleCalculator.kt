package app.luminous.core.development

import app.luminous.core.storage.DevelopmentMode
import java.time.Instant
import java.time.LocalTime
import java.time.ZoneId

data class RevealSchedule(
    val revealAt: Instant,
    val isPendingReveal: Boolean,
)

object RevealScheduleCalculator {
    fun calculate(
        capturedAt: Instant,
        mode: DevelopmentMode,
        revealHour: Int,
        revealMinute: Int,
        zoneId: ZoneId = ZoneId.systemDefault(),
    ): RevealSchedule {
        if (mode == DevelopmentMode.INSTANT) {
            return RevealSchedule(revealAt = capturedAt, isPendingReveal = false)
        }

        val localDate = capturedAt.atZone(zoneId).toLocalDate()
        val scheduled = localDate
            .atTime(LocalTime.of(revealHour.coerceIn(0, 23), revealMinute.coerceIn(0, 59)))
            .atZone(zoneId)
            .toInstant()

        return if (capturedAt.isBefore(scheduled)) {
            RevealSchedule(revealAt = scheduled, isPendingReveal = true)
        } else {
            RevealSchedule(revealAt = capturedAt, isPendingReveal = false)
        }
    }
}
