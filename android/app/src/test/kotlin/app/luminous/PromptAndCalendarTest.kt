package app.luminous

import app.luminous.core.inspiration.InspirationEngine
import app.luminous.core.inspiration.PromptService
import app.luminous.core.inspiration.PromptStore
import app.luminous.core.time.Clock
import app.luminous.core.time.DayKeyProvider
import app.luminous.features.journal.CalendarMonthNavigation
import app.luminous.features.journal.YearMonthKey
import app.luminous.models.DailyPromptRecord
import app.luminous.models.InspirationMode
import app.luminous.models.PhotoPrompt
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.ZoneOffset

private class InMemoryPromptStore : PromptStore {
    private val records = linkedMapOf<String, DailyPromptRecord>()

    override suspend fun getByDayKey(dayKey: String): DailyPromptRecord? = records[dayKey]

    override suspend fun getRecent(limit: Int): List<DailyPromptRecord> =
        records.values.sortedByDescending { it.dayKey }.take(limit)

    override suspend fun insert(record: DailyPromptRecord) {
        records[record.dayKey] = record
    }

    override suspend fun update(record: DailyPromptRecord) {
        records[record.dayKey] = record
    }

    override suspend fun deleteByDayKey(dayKey: String) {
        records.remove(dayKey)
    }
}

class PromptAndCalendarTest {
    private val json = Json { ignoreUnknownKeys = true }

    private val samplePrompts = listOf(
        PhotoPrompt(id = "poetry-001", title = "枝叶的另一面", hint = "hint", type = "poetry", group = "poetry"),
        PhotoPrompt(id = "color-001", title = "鼠尾草绿", hint = "hint", type = "color", group = "color"),
        PhotoPrompt(id = "geometry-001", title = "圆形", hint = "hint", type = "geometry", group = "geometry"),
        PhotoPrompt(id = "light-001", title = "逆光", hint = "hint", type = "light", group = "light"),
        PhotoPrompt(id = "narrative-002", title = "如果今天是一部电影？", hint = "hint", type = "narrative", group = "narrative", isSpecial = true),
    )

    @Test
    fun inspirationEngineChoosesDistinctTypesAndAvoidsRecentIds() {
        val engine = InspirationEngine(samplePrompts, randomIndex = { 0 })
        val chosen = engine.choose(count = 3, recentIds = setOf("poetry-001"))
        assertEquals(3, chosen.size)
        assertFalse(chosen.any { it.id == "poetry-001" })
        assertEquals(3, chosen.map { it.type }.toSet().size)
    }

    @Test
    fun preferredModeTakesEffectNextDayAndChoiceRequiresConfirmation() = runTest {
        val store = InMemoryPromptStore()
        var currentInstant = Instant.parse("2026-12-11T09:00:00Z")
        var preferredMode = InspirationMode.SERENDIPITY
        val service = PromptService(
            store = store,
            prompts = samplePrompts,
            preferredModeProvider = { preferredMode },
            clock = object : Clock { override fun now(): Instant = currentInstant },
            dayKeys = DayKeyProvider { ZoneOffset.UTC },
            randomIndex = { 0 },
        )

        val day1 = service.today()
        assertEquals(InspirationMode.SERENDIPITY, day1.mode)
        assertNotNull(day1.selectedPrompt)

        // Changing preferred mode today does not mutate today's persisted prompt
        preferredMode = InspirationMode.CHOICE
        assertEquals(InspirationMode.SERENDIPITY, service.today().mode)

        // Next natural day picks up CHOICE mode with 3 unconfirmed candidates
        currentInstant = Instant.parse("2026-12-12T09:00:00Z")
        val day2 = service.today()
        assertEquals(InspirationMode.CHOICE, day2.mode)
        assertEquals(3, day2.candidates.size)
        assertFalse(day2.isConfirmed)
        assertNull(day2.selectedPrompt)

        val confirmed = service.confirmChoice(day2.candidates[1].id)
        assertTrue(confirmed.isConfirmed)
        assertEquals(day2.candidates[1].id, confirmed.selectedPrompt?.id)
    }

    @Test
    fun calendarCasesMonthLayoutsAndNavigationBounds() {
        val stream = javaClass.classLoader?.getResourceAsStream("calendar-cases.json")
        assertNotNull(stream)
        val root = json.parseToJsonElement(stream!!.bufferedReader().readText()).jsonObject
        val monthCases = root["monthLayoutCases"]!!.jsonArray

        for (item in monthCases) {
            val obj = item.jsonObject
            val year = obj["year"]!!.jsonPrimitive.int
            val month = obj["month"]!!.jsonPrimitive.int
            val expectedDays = obj["expectedDaysInMonth"]!!.jsonPrimitive.int
            assertEquals(expectedDays, YearMonthKey(year, month).daysInMonth())
        }

        val nav = CalendarMonthNavigation(
            clock = object : Clock { override fun now(): Instant = Instant.parse("2026-12-11T09:00:00Z") },
            zoneProvider = { ZoneOffset.UTC },
        )
        assertTrue(nav.isCurrentMonth)
        assertFalse(nav.canAdvance)
        assertFalse(nav.shift(1))
        assertTrue(nav.shift(-1))
        assertEquals(YearMonthKey(2026, 11), nav.selected)
        assertTrue(nav.canAdvance)
        nav.returnToCurrentMonth()
        assertEquals(YearMonthKey(2026, 12), nav.selected)
    }

    @Test
    fun defaultInspirationModeIsChoice() {
        assertEquals(InspirationMode.CHOICE, app.luminous.core.storage.UserSettings().inspirationMode)
        assertEquals(InspirationMode.CHOICE, InspirationMode.fromRaw(null))
    }

    @Test
    fun regenerateTodayBlockedWhenShutterConsumed() = kotlinx.coroutines.test.runTest {
        val store = InMemoryPromptStore()
        val service = PromptService(
            store = store,
            prompts = samplePrompts,
            preferredModeProvider = { InspirationMode.CHOICE },
            clock = object : Clock { override fun now(): Instant = Instant.parse("2026-12-11T09:00:00Z") },
            dayKeys = DayKeyProvider { ZoneOffset.UTC },
        )
        val initial = service.today()
        val chosen = service.confirmChoice(initial.candidates.first().id)

        var threw = false
        try {
            service.regenerateToday(isShutterConsumed = true)
        } catch (e: app.luminous.core.inspiration.PromptException.ShutterConsumed) {
            threw = true
        }
        assertTrue(threw)
        assertEquals(chosen.prompt.id, service.today().prompt.id)

        val reset = service.regenerateToday(isShutterConsumed = false)
        assertFalse(reset.isConfirmed)
        assertEquals(3, reset.candidates.size)
    }
}
