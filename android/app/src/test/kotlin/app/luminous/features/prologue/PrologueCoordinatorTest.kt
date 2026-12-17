package app.luminous.features.prologue

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

private class InMemoryPrologueStore(
    initialEnabled: Boolean? = null,
    initialLastDayKey: String? = null,
) : PrologueStore {
    private val booleans = mutableMapOf<String, Boolean>().apply {
        if (initialEnabled != null) put(PrologueCoordinator.KEY_ENABLED, initialEnabled)
    }
    private val strings = mutableMapOf<String, String>().apply {
        if (initialLastDayKey != null) put(PrologueCoordinator.KEY_LAST_DAY_KEY, initialLastDayKey)
    }

    override fun getBoolean(key: String, defaultValue: Boolean): Boolean =
        booleans[key] ?: defaultValue

    override fun putBoolean(key: String, value: Boolean) {
        booleans[key] = value
    }

    override fun getString(key: String): String? = strings[key]

    override fun putString(key: String, value: String) {
        strings[key] = value
    }
}

class PrologueCoordinatorTest {
    @Test
    fun defaultEnabled_showsOncePerPhotographyDay() {
        val store = InMemoryPrologueStore()
        val firstLaunch = PrologueCoordinator(store)

        assertTrue(firstLaunch.isEnabled.value)
        assertTrue(firstLaunch.evaluateOnLaunch(todayKey = "2026-12-17"))
        assertEquals(PrologueDisplayState.SHOWING, firstLaunch.displayState.value)
        assertEquals(ProloguePresentationSource.AUTOMATIC, firstLaunch.presentationSource.value)

        firstLaunch.markDismissed()
        assertEquals(PrologueDisplayState.HIDDEN, firstLaunch.displayState.value)

        // Same day cold launch does not show again
        val secondLaunchSameDay = PrologueCoordinator(store)
        assertFalse(secondLaunchSameDay.evaluateOnLaunch(todayKey = "2026-12-17"))
        assertEquals(PrologueDisplayState.HIDDEN, secondLaunchSameDay.displayState.value)

        // Next day cold launch shows again
        val nextDayLaunch = PrologueCoordinator(store)
        assertTrue(nextDayLaunch.evaluateOnLaunch(todayKey = "2026-12-18"))
        assertEquals(PrologueDisplayState.SHOWING, nextDayLaunch.displayState.value)
    }

    @Test
    fun disabledSwitch_preventsAutoLaunch_butAllowsPreview() {
        val store = InMemoryPrologueStore()
        val coordinator = PrologueCoordinator(store)
        coordinator.setEnabled(false)

        assertFalse(coordinator.evaluateOnLaunch(todayKey = "2026-12-17"))
        assertEquals(PrologueDisplayState.HIDDEN, coordinator.displayState.value)

        coordinator.presentPreview()
        assertEquals(PrologueDisplayState.SHOWING, coordinator.displayState.value)
        assertEquals(ProloguePresentationSource.PREVIEW, coordinator.presentationSource.value)
        assertEquals(null, store.getString(PrologueCoordinator.KEY_LAST_DAY_KEY))
    }

    @Test
    fun preview_doesNotConsumeDailyQuota() {
        val store = InMemoryPrologueStore()
        val previewSession = PrologueCoordinator(store)
        previewSession.presentPreview()
        assertEquals(ProloguePresentationSource.PREVIEW, previewSession.presentationSource.value)
        previewSession.markDismissed()

        val nextColdLaunch = PrologueCoordinator(store)
        assertTrue(nextColdLaunch.evaluateOnLaunch(todayKey = "2026-12-17"))
        assertEquals(ProloguePresentationSource.AUTOMATIC, nextColdLaunch.presentationSource.value)
    }

    @Test
    fun blockedBySpecialFlow_doesNotConsumeDailyQuota() {
        val store = InMemoryPrologueStore()
        val deepLinkLaunch = PrologueCoordinator(store)
        assertFalse(
            deepLinkLaunch.evaluateOnLaunch(
                todayKey = "2026-12-17",
                isBlockedBySpecialFlow = true,
            ),
        )
        assertEquals(null, store.getString(PrologueCoordinator.KEY_LAST_DAY_KEY))

        val normalLaunch = PrologueCoordinator(store)
        assertTrue(normalLaunch.evaluateOnLaunch(todayKey = "2026-12-17"))
    }
}
