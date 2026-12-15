package app.luminous

import app.luminous.core.chroma.ChromaAnalysisConfig
import app.luminous.core.chroma.ChromaAnalysisStatus
import app.luminous.core.chroma.ChromaAnalyzer
import app.luminous.core.chroma.ChromaOKLab
import app.luminous.core.chroma.ChromaPalette
import app.luminous.core.chroma.ChromaPaletteColor
import app.luminous.core.chroma.ChromaSignature
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class ChromaTests {
    private val json = Json { ignoreUnknownKeys = true }

    private fun loadPalette(): ChromaPalette {
        val candidates = listOf(
            File("../shared/colors/chroma_palette.json"),
            File("shared/colors/chroma_palette.json"),
            File("../../shared/colors/chroma_palette.json"),
        )
        val file = candidates.first { it.exists() }
        val colors = json.decodeFromString<List<ChromaPaletteColor>>(file.readText())
        return ChromaPalette(colors)
    }

    @Test
    fun `palette has 256 unique colors across 16 families`() {
        val palette = loadPalette()
        assertEquals(256, palette.colors.size)
        assertEquals(256, palette.colors.map { it.id }.toSet().size)
        assertEquals(256, palette.colors.map { it.hex }.toSet().size)
        assertEquals(256, palette.colors.map { it.nameZh }.toSet().size)
        assertEquals(256, palette.colors.map { it.nameEn }.toSet().size)

        val byFamily = palette.colors.groupBy { it.family }
        assertEquals(16, byFamily.size)
        byFamily.forEach { (family, items) ->
            assertEquals("Family $family should have 16 colors", 16, items.size)
        }

        palette.colors.forEach { item ->
            val matched = palette.match(item.hex, neutralChromaThreshold = 0.0)
            assertNotNull(matched)
            assertEquals(item.id, matched!!.first.id)
        }
    }

    @Test
    fun `oklab conversion and nearest neighbor matching preserve real hex`() {
        val palette = loadPalette()
        val matched = palette.match("#B47A48")
        assertNotNull(matched)
        assertEquals("秋日琥珀", matched!!.first.nameZh)
        assertEquals("Autumn Amber", matched.first.nameEn)
        assertEquals("#B87945", matched.first.hex)

        val white = ChromaOKLab.fromSRGB(1.0, 1.0, 1.0)
        assertEquals(1.0, white.l, 0.01)
        assertEquals(0.0, white.chroma, 0.01)

        val black = ChromaOKLab.fromSRGB(0.0, 0.0, 0.0)
        assertEquals(0.0, black.l, 0.01)
    }

    @Test
    fun `wcag foreground contrast and aggregation choose consistent representative color`() {
        val palette = loadPalette()
        val amber = ChromaSignature(
            representativeHex = "#B47A48",
            red = 180,
            green = 122,
            blue = 72,
            colorNameID = "chroma_autumn_amber",
            colorNameZh = "秋日琥珀",
            colorNameEn = "Autumn Amber",
            referenceHex = "#B87945",
            matchDistance = 0.01,
            analyzedAtEpochMillis = 1000L,
            analysisStatus = ChromaAnalysisStatus.COMPLETED,
        )
        val night = ChromaSignature(
            representativeHex = "#111315",
            red = 17,
            green = 19,
            blue = 21,
            colorNameID = "chroma_deep_night",
            colorNameZh = "深夜",
            colorNameEn = "Deep Night",
            referenceHex = "#111315",
            matchDistance = 0.0,
            analyzedAtEpochMillis = 1000L,
        )
        val snow = ChromaSignature(
            representativeHex = "#FAF9F6",
            red = 250,
            green = 249,
            blue = 246,
            colorNameID = "chroma_first_snow",
            colorNameZh = "初雪",
            colorNameEn = "First Snow",
            referenceHex = "#FAF9F6",
            matchDistance = 0.0,
            analyzedAtEpochMillis = 1000L,
        )

        assertFalse(night.prefersDarkForeground)
        assertTrue(snow.prefersDarkForeground)

        val agg = ChromaAnalyzer.aggregate(listOf(amber, amber, night), palette, ChromaAnalysisConfig())
        assertNotNull(agg)
        assertEquals("#B47A48", agg!!.representativeHex)
    }
}
