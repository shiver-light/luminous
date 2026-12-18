package app.luminous.features.journal

import android.content.SharedPreferences
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TimeExceptionPolicyTest {

    private class InMemorySharedPreferences : SharedPreferences {
        private val data = mutableMapOf<String, Any?>()

        override fun getAll(): MutableMap<String, *> = data.toMutableMap()
        override fun getString(key: String?, defValue: String?): String? = data[key] as? String ?: defValue
        override fun getStringSet(key: String?, defValues: MutableSet<String>?): MutableSet<String>? = defValues
        override fun getInt(key: String?, defValue: Int): Int = data[key] as? Int ?: defValue
        override fun getLong(key: String?, defValue: Long): Long = data[key] as? Long ?: defValue
        override fun getFloat(key: String?, defValue: Float): Float = data[key] as? Float ?: defValue
        override fun getBoolean(key: String?, defValue: Boolean): Boolean = data[key] as? Boolean ?: defValue
        override fun contains(key: String?): Boolean = data.containsKey(key)
        override fun registerOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}
        override fun unregisterOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}

        override fun edit(): SharedPreferences.Editor = object : SharedPreferences.Editor {
            private val pending = mutableMapOf<String, Any?>()
            private var clearAll = false

            override fun putString(key: String?, value: String?) = apply { if (key != null) pending[key] = value }
            override fun putStringSet(key: String?, values: MutableSet<String>?) = apply { if (key != null) pending[key] = values }
            override fun putInt(key: String?, value: Int) = apply { if (key != null) pending[key] = value }
            override fun putLong(key: String?, value: Long) = apply { if (key != null) pending[key] = value }
            override fun putFloat(key: String?, value: Float) = apply { if (key != null) pending[key] = value }
            override fun putBoolean(key: String?, value: Boolean) = apply { if (key != null) pending[key] = value }
            override fun remove(key: String?) = apply { if (key != null) pending[key] = null }
            override fun clear() = apply { clearAll = true }
            override fun commit(): Boolean {
                apply()
                return true
            }

            override fun apply() {
                if (clearAll) data.clear()
                pending.forEach { (k, v) ->
                    if (v == null) data.remove(k) else data[k] = v
                }
            }
        }
    }

    private fun newStore(isUnlimited: Boolean): TimeExceptionUsageStore =
        TimeExceptionUsageStore(prefs = InMemorySharedPreferences(), isUnlimitedOverride = isUnlimited)

    @Test
    fun releaseModeTracksEachEggIndependentlyUpToFivePerDay() {
        val store = newStore(isUnlimited = false)
        val day = "2026-12-17"
        val user = "user-a"

        assertEquals(0, store.usedCount(day, user))
        assertEquals(7, store.remainingCount(day, user))

        for ((index, egg) in TimeExceptionSpecialDate.ALL.withIndex()) {
            assertTrue(store.canUse(egg.id, day, user))
            val opId = "op-$index"
            assertTrue(store.beginUsage(egg.id, day, user, opId, TimeExceptionAction.RESET_SHUTTER))
            store.commitUsage(opId)
            assertFalse(store.canUse(egg.id, day, user))
            assertEquals(index + 1, store.usedCount(day, user))
        }

        // Plus self_birthday and partner_birthday = 7 max
        assertTrue(store.beginUsage("self_birthday", day, user, "op-self", TimeExceptionAction.RESET_SHUTTER, dateKey = "07-24"))
        store.commitUsage("op-self")
        assertTrue(store.beginUsage("partner_birthday", day, user, "op-partner", TimeExceptionAction.RESET_SHUTTER, dateKey = "08-10"))
        store.commitUsage("op-partner")

        assertEquals(7, store.usedCount(day, user))
        assertEquals(0, store.remainingCount(day, user))
        assertTrue(store.canUse("egg_01", "2026-12-18", user))
    }

    @Test
    fun mergedDateConsumesAllSourcesAndCountsOnce() {
        val store = newStore(isUnlimited = false)
        val day = "2026-12-17"
        val user = "user-a"
        val merged = TimeExceptionResolvedEntry(
            dateKey = "11-01",
            eggIds = listOf("egg_01", "self_birthday"),
            primaryEggId = "self_birthday",
            category = TimeExceptionQuoteCategory.SELF_BIRTHDAY,
        )
        assertTrue(store.canUse(merged, day, user))
        assertTrue(
            store.beginUsage(
                eggId = merged.primaryEggId,
                dayKey = day,
                userId = user,
                operationId = "op-merged",
                action = TimeExceptionAction.RESET_SHUTTER,
                eggIds = merged.eggIds,
                dateKey = merged.dateKey,
            ),
        )
        store.commitUsage("op-merged")
        assertEquals(1, store.usedCount(day, user))
        assertFalse(store.canUse("egg_01", day, user))
        assertFalse(store.canUse("self_birthday", day, user))
    }

    @Test
    fun birthdayShuffleBagCoversAll12WithoutDuplicatesAndMigratesLegacyCache() {
        val prefs = InMemorySharedPreferences()
        prefs.edit()
            .putBoolean("te_first_discovery_v1_user-a_SELF_BIRTHDAY", true)
            .putString("te_last_template_v1_SELF_BIRTHDAY", "SELF_01")
            .apply()

        val quotes = (1..12).map { i ->
            SharedBirthdayQuoteEntry(
                id = "BIRTHDAY_%02d".format(i),
                language = if (i in 5..7) "en" else "zh-Hans",
                type = "poetry",
                lines = listOf("line $i"),
                author = "Author $i",
                work = "Work $i",
            )
        }
        val resolver = TimeExceptionTextResolver(
            context = null,
            prefs = prefs,
            catalogOverride = SharedBirthdayQuotesCatalog(version = 2, category = "birthday", quotes = quotes),
        )

        val round1 = (1..12).map { resolver.nextBirthdayQuote().id }
        assertEquals(12, round1.toSet().size)
        val nextRoundFirst = resolver.nextBirthdayQuote().id
        assertTrue(nextRoundFirst != round1.last())
        assertFalse(prefs.contains("te_first_discovery_v1_user-a_SELF_BIRTHDAY"))
        assertFalse(prefs.contains("te_last_template_v1_SELF_BIRTHDAY"))
    }

    @Test
    fun cancelledUsageDoesNotConsumeQuota() {
        val store = newStore(isUnlimited = false)
        val day = "2026-12-17"
        val user = "user-a"

        assertTrue(store.beginUsage("egg_01", day, user, "op-fail", TimeExceptionAction.RESELECT_INSPIRATION))
        store.cancelUsage("op-fail")

        assertEquals(0, store.usedCount(day, user))
        assertTrue(store.canUse("egg_01", day, user))
    }

    @Test
    fun partnerUsersHaveIndependentQuotasAndLocalMigratesOnce() {
        val store = newStore(isUnlimited = false)
        val day = "2026-12-17"
        val localId = store.resolvedUserId(null)
        assertTrue(store.beginUsage("egg_01", day, localId, "op-local", TimeExceptionAction.RESET_SHUTTER))
        store.commitUsage("op-local")

        val boundA = store.resolvedUserId("user-a")
        assertEquals(1, store.usedCount(day, boundA))
        assertFalse(store.canUse("egg_01", day, boundA))

        assertTrue(store.canUse("egg_01", day, "user-b"))
        assertEquals(0, store.usedCount(day, "user-b"))
    }

    @Test
    fun debugModeIsUnlimitedAndTracksActualUsage() {
        val store = newStore(isUnlimited = true)
        val day = "2026-12-17"
        val userA = "user-a"
        val userB = "user-b"

        assertTrue(TimeExceptionPolicy.shouldTrackUsage)
        assertTrue(TimeExceptionPolicy.shouldShowTimeMarks)

        repeat(8) { idx ->
            assertTrue(store.canUse("egg_01", day, userA))
            assertTrue(store.beginUsage("egg_01", day, userA, "op-dbg-$idx", TimeExceptionAction.RESET_SHUTTER))
            store.commitUsage("op-dbg-$idx")
        }
        // Duplicate commit must not double count.
        store.commitUsage("op-dbg-0")
        // Cancelled / uncommitted operations must not increment count.
        assertTrue(store.beginUsage("egg_01", day, userA, "op-cancel", TimeExceptionAction.RESELECT_INSPIRATION))
        store.cancelUsage("op-cancel")

        assertEquals(8, store.usedCount(day, userA))
        assertEquals(7, store.usedCount(day, userA).coerceAtMost(TimeExceptionPolicy.maximumDailyUsage))
        // Partner and next-day isolation.
        assertEquals(0, store.usedCount(day, userB))
        assertEquals(0, store.usedCount("2026-12-18", userA))
    }
}
