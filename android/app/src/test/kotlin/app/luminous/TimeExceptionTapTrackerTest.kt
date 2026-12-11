package app.luminous

import app.luminous.features.journal.TimeExceptionTapTracker
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TimeExceptionTapTrackerTest {
    private val specialKeys = listOf(
        "1991-11-01",
        "2002-04-29",
        "1966-06-09",
        "1965-05-21",
        "2023-11-05",
    )

    @Test
    fun triggersOnTenthTapForAllFiveSpecialDates() {
        var now = 1_000L
        val tracker = TimeExceptionTapTracker(nowMillisProvider = { now })

        assertEquals(5, TimeExceptionTapTracker.TRIGGER_KEYS.size)
        for (key in specialKeys) {
            repeat(9) {
                now += 200L
                assertFalse(tracker.register(key))
            }
            now += 200L
            assertTrue("Expected 10th tap on $key to trigger", tracker.register(key))
        }
    }

    @Test
    fun resetsCountWhenSwitchingDatesOrExceedingInterval() {
        var now = 1_000L
        val tracker = TimeExceptionTapTracker(nowMillisProvider = { now })

        repeat(5) {
            now += 100L
            assertFalse(tracker.register("1991-11-01"))
        }

        // Switching date resets counter
        now += 100L
        assertFalse(tracker.register("2002-04-29"))
        repeat(8) {
            now += 100L
            assertFalse(tracker.register("2002-04-29"))
        }
        now += 100L
        assertTrue(tracker.register("2002-04-29"))

        // Exceeding 1.5s interval resets counter
        repeat(6) {
            now += 100L
            assertFalse(tracker.register("1966-06-09"))
        }
        now += 1_600L
        assertFalse(tracker.register("1966-06-09")) // starts at 1 again
        repeat(8) {
            now += 100L
            assertFalse(tracker.register("1966-06-09"))
        }
        now += 100L
        assertTrue(tracker.register("1966-06-09"))
    }

    @Test
    fun ignoresNonSpecialDates() {
        var now = 1_000L
        val tracker = TimeExceptionTapTracker(nowMillisProvider = { now })
        repeat(15) {
            now += 100L
            assertFalse(tracker.register("2026-12-11"))
        }
    }
}
