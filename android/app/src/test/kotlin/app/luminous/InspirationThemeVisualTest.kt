package app.luminous

import app.luminous.models.PhotoPrompt
import app.luminous.models.ThemeType
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class InspirationThemeVisualTest {

    private val json = Json { ignoreUnknownKeys = true }

    private fun loadSharedPrompts(): List<PhotoPrompt> {
        val file = listOf(
            File("shared/inspiration/prompts.json"),
            File("../shared/inspiration/prompts.json"),
            File("../../shared/inspiration/prompts.json"),
        ).firstOrNull { it.isFile }
        requireNotNull(file) { "shared/inspiration/prompts.json not found" }
        return json.decodeFromString(file.readText())
    }

    @Test
    fun `shared prompts catalog matches exact 880 counts and unique ids`() {
        val prompts = loadSharedPrompts()
        assertEquals(880, prompts.size)
        assertEquals(880, prompts.map { it.id }.toSet().size)
        assertEquals(6, prompts.count { it.isSpecial == true })

        val counts = prompts.groupingBy { ThemeType.fromRaw(it.type) }.eachCount()
        assertEquals(200, counts[ThemeType.POETRY])
        assertEquals(50, counts[ThemeType.CHARACTER])
        assertEquals(80, counts[ThemeType.COLOR])
        assertEquals(40, counts[ThemeType.COLOR_PAIR])
        assertEquals(30, counts[ThemeType.GEOMETRY])
        assertEquals(30, counts[ThemeType.LIGHT])
        assertEquals(50, counts[ThemeType.EMOTION])
        assertEquals(40, counts[ThemeType.TEXTURE])
        assertEquals(20, counts[ThemeType.SYMBOL])
        assertEquals(30, counts[ThemeType.PERSPECTIVE])
        assertEquals(50, counts[ThemeType.CONSTRAINT])
        assertEquals(100, counts[ThemeType.NARRATIVE])
        assertEquals(60, counts[ThemeType.CONTRAST])
        assertEquals(100, counts[ThemeType.OBJECT])
    }

    @Test
    fun `all 880 themes have valid structured visual parameters`() {
        val prompts = loadSharedPrompts()
        val hexRegex = Regex("^#[0-9A-Fa-f]{6}$")

        prompts.forEach { p ->
            assertTrue("Empty title on ${p.id}", p.title.isNotBlank())
            assertTrue("Empty hint on ${p.id}", p.hint.isNotBlank())
            when (ThemeType.fromRaw(p.type)) {
                ThemeType.COLOR -> {
                    val colors = p.visual?.colors.orEmpty()
                    assertEquals("Color count for ${p.id}", 1, colors.size)
                    assertTrue("Invalid hex on ${p.id}: ${colors[0]}", hexRegex.matches(colors[0]))
                }
                ThemeType.COLOR_PAIR -> {
                    val colors = p.visual?.colors.orEmpty()
                    assertEquals("ColorPair count for ${p.id}", 2, colors.size)
                    colors.forEach { hex ->
                        assertTrue("Invalid hex on ${p.id}: $hex", hexRegex.matches(hex))
                    }
                }
                ThemeType.CHARACTER, ThemeType.SYMBOL -> {
                    assertNotNull("Missing glyph on ${p.id}", p.visual?.glyph)
                }
                ThemeType.GEOMETRY -> {
                    assertNotNull("Missing geometry key on ${p.id}", p.visual?.geometry)
                }
                ThemeType.LIGHT, ThemeType.EMOTION, ThemeType.TEXTURE, ThemeType.PERSPECTIVE -> {
                    assertNotNull("Missing style key on ${p.id}", p.visual?.style)
                }
                ThemeType.OBJECT -> {
                    assertNotNull("Missing object key on ${p.id}", p.visual?.`object`)
                }
                ThemeType.CONTRAST -> {
                    assertTrue("Empty contrast title on ${p.id}", p.title.isNotBlank())
                }
                ThemeType.POETRY, ThemeType.NARRATIVE, ThemeType.CONSTRAINT -> Unit
            }
        }
    }
}
