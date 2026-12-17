package app.luminous.features.journal

data class TimeExceptionTapResult(
    val tapCount: Int,
    val triggered: Boolean,
)

class TimeExceptionTapTracker(
    private val nowMillisProvider: () -> Long = { System.currentTimeMillis() },
) {
    private var count: Int = 0
    private var lastDayKey: String? = null
    private var lastTapMillis: Long = 0L

    fun register(dayKey: String): Boolean = registerTap(dayKey).triggered

    fun registerTap(dayKey: String, isTriggerable: Boolean = dayKey in TRIGGER_KEYS): TimeExceptionTapResult {
        if (!isTriggerable) {
            reset()
            return TimeExceptionTapResult(tapCount = 0, triggered = false)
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
            return TimeExceptionTapResult(tapCount = REQUIRED_TAPS, triggered = true)
        }
        return TimeExceptionTapResult(tapCount = count, triggered = false)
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
