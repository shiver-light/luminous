package app.luminous.core.time

import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

interface Clock {
    fun now(): Instant
}

object SystemClock : Clock {
    override fun now(): Instant = Instant.now()
}

class DayKeyProvider(
    private val zoneProvider: () -> ZoneId = { ZoneId.systemDefault() },
) {
    private val formatter: DateTimeFormatter = DateTimeFormatter.ISO_LOCAL_DATE

    fun key(instant: Instant): String =
        instant.atZone(zoneProvider()).toLocalDate().format(formatter)
}
