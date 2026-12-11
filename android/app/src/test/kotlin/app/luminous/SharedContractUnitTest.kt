package app.luminous

import app.luminous.core.shutter.ShutterState
import app.luminous.core.time.DayKeyProvider
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Test
import java.time.Instant
import java.time.ZoneId

class SharedContractUnitTest {
    private val json = Json { ignoreUnknownKeys = true }

    @Test
    fun calendarCasesMatchDayKeyProvider() {
        val stream = javaClass.classLoader?.getResourceAsStream("calendar-cases.json")
        assertNotNull("calendar-cases.json must be available on test classpath", stream)
        val root = json.parseToJsonElement(stream!!.bufferedReader().readText()).jsonObject
        val dayKeyCases = root["dayKeyCases"]!!.jsonArray

        for (caseElement in dayKeyCases) {
            val obj = caseElement.jsonObject
            val timestampUtc = obj["timestampUTC"]!!.jsonPrimitive.content
            val timeZoneId = obj["timeZoneID"]!!.jsonPrimitive.content
            val expected = obj["expectedDayKey"]!!.jsonPrimitive.content

            val provider = DayKeyProvider { ZoneId.of(timeZoneId) }
            val actual = provider.key(Instant.parse(timestampUtc))
            assertEquals("Mismatch for ${obj["id"]}", expected, actual)
        }
    }

    @Test
    fun shutterStateRawValuesRoundTrip() {
        assertEquals(ShutterState.CAPTURING, ShutterState.fromRaw("capturing"))
        assertEquals(ShutterState.PROCESSING, ShutterState.fromRaw("processing"))
        assertEquals(ShutterState.PENDING_REVEAL, ShutterState.fromRaw("pendingReveal"))
        assertEquals(ShutterState.REVEALED, ShutterState.fromRaw("revealed"))
        assertEquals(ShutterState.FAILED_CONSUMED, ShutterState.fromRaw("failedConsumed"))
        assertEquals(ShutterState.DELETED, ShutterState.fromRaw("deleted"))
        assertEquals(ShutterState.FAILED_CONSUMED, ShutterState.fromRaw("unknown_legacy"))
    }
}
