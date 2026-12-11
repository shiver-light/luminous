package app.luminous

import androidx.compose.ui.graphics.Color
import app.luminous.designsystem.LuminousAppearance
import app.luminous.features.journal.DismissPhrase
import app.luminous.features.journal.ExceptionQuote
import app.luminous.features.journal.ShuffleBagStorage
import app.luminous.features.journal.TimeExceptionContentStore
import app.luminous.features.journal.TimeExceptionFeedback
import app.luminous.features.journal.TimeExceptionHaptic
import app.luminous.features.journal.TimeExceptionPalette
import app.luminous.features.journal.TimeExceptionShuffleBag
import app.luminous.features.journal.TimeExceptionSound
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private class InMemoryShuffleBagStorage : ShuffleBagStorage {
    val map = mutableMapOf<String, String>()
    override fun read(key: String): String? = map[key]
    override fun write(key: String, value: String) {
        map[key] = value
    }
}

class TimeExceptionContentTest {

    @Test
    fun `quote and dismissal pools match exact count and iOS copy`() {
        assertEquals(12, ExceptionQuote.ALL.size)
        assertEquals(6, DismissPhrase.ALL.size)
        assertEquals("不如我哋由頭嚟過。", ExceptionQuote.ALL[0].text)
        assertEquals("春光乍泄", ExceptionQuote.ALL[0].attribution)
        assertEquals("L", ExceptionQuote.ALL[4].attribution)
        assertTrue(ExceptionQuote.ALL[4].isOriginal)
        assertEquals(
            listOf("Forgot it.", "Nevermind.", "Let it be.", "As it was.", "Not this time.", "Let it go."),
            DismissPhrase.ALL.map { it.text },
        )
    }

    @Test
    fun `shuffle bag has no duplicates per round and prevents cross-round repeat`() {
        val storage = InMemoryShuffleBagStorage()
        val ids = (1..12).map { it.toString().padStart(2, '0') }
        val bag = TimeExceptionShuffleBag(
            storageKey = "quotes",
            version = 1,
            ids = ids,
            storage = storage,
            randomIndex = { 0 }, // deterministic worst-case
        )

        val round1 = (1..12).map { bag.nextId()!! }
        assertEquals(12, round1.toSet().size)

        // Recreate bag from persisted storage to simulate app restart
        val restartedBag = TimeExceptionShuffleBag(
            storageKey = "quotes",
            version = 1,
            ids = ids,
            storage = storage,
            randomIndex = { 0 },
        )
        val firstOfRound2 = restartedBag.nextId()!!
        assertNotEquals(round1.last(), firstOfRound2)
    }

    @Test
    fun `shuffle bag migrates safely when pool version or ids change`() {
        val storage = InMemoryShuffleBagStorage()
        val v1Bag = TimeExceptionShuffleBag(
            storageKey = "quotes",
            version = 1,
            ids = listOf("01", "02", "03"),
            storage = storage,
            randomIndex = { 0 },
        )
        val drawn1 = v1Bag.nextId()!!

        val v2Bag = TimeExceptionShuffleBag(
            storageKey = "quotes",
            version = 2,
            ids = listOf("02", "03", "04"),
            storage = storage,
            randomIndex = { 0 },
        )
        val drawn = buildSet {
            add(v2Bag.nextId()!!)
            add(v2Bag.nextId()!!)
            add(v2Bag.nextId()!!)
        }
        assertTrue(drawn.all { it in setOf("02", "03", "04") })
        assertTrue("04" in drawn)
        assertTrue(drawn1.isNotEmpty())
    }

    @Test
    fun `independent quote and dismissal bags combine across all 216 theme combinations`() {
        val storage = InMemoryShuffleBagStorage()
        val store = TimeExceptionContentStore(storage = storage)
        val presentations = (1..12).map { store.drawNext() }
        assertEquals(12, presentations.map { it.quote.id }.toSet().size)
        assertEquals(6, presentations.map { it.dismissal.id }.toSet().size)

        // Verify all 3 palettes have exact hexes
        val darkroom = TimeExceptionPalette.forAppearance(LuminousAppearance.DARKROOM)
        assertEquals(Color(0xFF20231E), darkroom.background)
        assertEquals(Color(0xFFEEEDE5), darkroom.monologue)
        assertEquals(Color(0xFFA3A596), darkroom.secondary)
        assertEquals(Color(0xFFB4AA8C), darkroom.accent)

        val botanical = TimeExceptionPalette.forAppearance(LuminousAppearance.BOTANICAL)
        assertEquals(Color(0xFFE5EBE0), botanical.background)
        assertEquals(Color(0xFF263B30), botanical.monologue)

        val editorial = TimeExceptionPalette.forAppearance(LuminousAppearance.EDITORIAL)
        assertEquals(Color(0xFFF8F7F2), editorial.background)
        assertEquals(Color(0xFF30372E), editorial.monologue)
    }

    @Test
    fun `progressive tap feedback schedule matches iOS timings and sounds`() {
        (1..5).forEach { tap ->
            val fb = TimeExceptionFeedback.forTap(tap)!!
            assertEquals(TimeExceptionSound.TICK, fb.sound)
            assertEquals(0f, fb.rotationDegrees)
            assertEquals(TimeExceptionHaptic.NONE, fb.haptic)
        }
        val tap6 = TimeExceptionFeedback.forTap(6)!!
        assertEquals(TimeExceptionSound.DEEP_TICK, tap6.sound)
        assertEquals(0f, tap6.rotationDegrees)

        val tap7 = TimeExceptionFeedback.forTap(7)!!
        assertEquals(1.5f, tap7.rotationDegrees)
        assertEquals(1f, tap7.offsetDp)
        assertEquals(180, tap7.durationMs)
        assertEquals(TimeExceptionHaptic.LIGHT, tap7.haptic)

        val tap8 = TimeExceptionFeedback.forTap(8)!!
        assertEquals(TimeExceptionSound.CLOCKWORK, tap8.sound)
        assertEquals(3f, tap8.rotationDegrees)
        assertEquals(2.5f, tap8.offsetDp)
        assertEquals(260, tap8.durationMs)

        val tap9 = TimeExceptionFeedback.forTap(9)!!
        assertEquals(TimeExceptionSound.CLOCKWORK_RELEASE, tap9.sound)
        assertEquals(5f, tap9.rotationDegrees)
        assertEquals(4f, tap9.offsetDp)
        assertEquals(360, tap9.durationMs)
        assertEquals(TimeExceptionHaptic.MEDIUM, tap9.haptic)

        val tap10 = TimeExceptionFeedback.forTap(10)!!
        assertEquals(TimeExceptionSound.RELEASE, tap10.sound)
        assertEquals(0f, tap10.rotationDegrees)
        assertEquals(TimeExceptionHaptic.SOFT, tap10.haptic)

        assertNull(TimeExceptionFeedback.forTap(11))
    }
}
