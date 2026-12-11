package app.luminous

import app.luminous.core.imaging.ImageAdjustments
import app.luminous.core.imaging.SplitMix64
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

class FilmEngineAndPaperTest {
    private val json = Json { ignoreUnknownKeys = true }

    @Test
    fun splitMix64IsDeterministicAndZeroSeedSafe() {
        val a = SplitMix64(42uL)
        val b = SplitMix64(42uL)
        repeat(10) {
            assertEquals(a.next(), b.next())
        }

        val zeroSeed = SplitMix64(0uL)
        assertNotEquals(0uL, zeroSeed.next())
    }

    @Test
    fun imageAdjustmentsRoundTripSerialization() {
        val original = ImageAdjustments(
            exposure = 0.45f,
            contrast = 1.15f,
            saturation = 0.85f,
            warmth = -0.25f,
        )
        val encoded = json.encodeToString(original)
        val decoded = json.decodeFromString<ImageAdjustments>(encoded)
        assertEquals(original, decoded)
        assertTrue(ImageAdjustments().isIdentity)
    }

    @Test
    fun paperCropCasesFromSharedTestdataHaveConsistentDimensions() {
        val stream = javaClass.classLoader?.getResourceAsStream("calendar-cases.json")
        assertNotNull(stream)
        val root = json.parseToJsonElement(stream!!.bufferedReader().readText()).jsonObject
        val cropCases = root["paperCropCases"]!!.jsonArray
        assertEquals(3, cropCases.size)

        for (item in cropCases) {
            val obj = item.jsonObject
            val outSize = obj["outputSize"]!!.jsonObject
            val window = obj["expectedImagingWindowTopDown"]!!.jsonObject
            val outW = outSize["width"]!!.jsonPrimitive.int
            val outH = outSize["height"]!!.jsonPrimitive.int
            val winX = window["x"]!!.jsonPrimitive.int
            val winY = window["y"]!!.jsonPrimitive.int
            val winW = window["width"]!!.jsonPrimitive.int
            val winH = window["height"]!!.jsonPrimitive.int
            assertTrue(winX + winW <= outW)
            assertTrue(winY + winH <= outH)
        }
    }
}
