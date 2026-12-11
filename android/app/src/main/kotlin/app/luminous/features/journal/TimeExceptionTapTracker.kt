package app.luminous.features.journal

class TimeExceptionTapTracker(
    private val nowMillisProvider: () -> Long = { System.currentTimeMillis() },
) {
    private var count: Int = 0
    private var lastDayKey: String? = null
    private var lastTapMillis: Long = 0L

    fun register(dayKey: String): Boolean {
        if (dayKey !in TRIGGER_KEYS) {
            reset()
            return false
        }
        val now = nowMillisProvider()
        val timedOut = lastTapMillis > 0L && (now - lastTapMillis) > MAX_INTERVAL_MILLIS
        if (lastDayKey != dayKey || timedOut) {
            count = 0
        }
        lastDayKey = dayKey
        lastTapMillis = now
        count += 1
        if (count >= REQUIRED_TAPS) {
            reset()
            return true
        }
        return false
    }

    fun reset() {
        count = 0
        lastDayKey = null
        lastTapMillis = 0L
    }

    companion object {
        const val REQUIRED_TAPS = 10
        const val MAX_INTERVAL_MILLIS = 1_500L

        val TRIGGER_KEYS: Set<String> = setOf(
            "1991-11-01",
            "2002-04-29",
            "1966-06-09",
            "1965-05-21",
            "2023-11-05",
        )
    }
}
