package app.luminous

import androidx.compose.ui.graphics.Color
import app.luminous.designsystem.BotanicalLuminousColors
import app.luminous.designsystem.DarkroomLuminousColors
import app.luminous.designsystem.LuminousAppearance
import app.luminous.designsystem.LuminousLayoutVariant
import app.luminous.designsystem.LuminousNavigationStyle
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class AppearanceThemeTest {

    @Test
    fun `fromId resolves known themes and falls back to editorial`() {
        assertEquals(LuminousAppearance.EDITORIAL, LuminousAppearance.fromId("editorial"))
        assertEquals(LuminousAppearance.BOTANICAL, LuminousAppearance.fromId("botanical"))
        assertEquals(LuminousAppearance.DARKROOM, LuminousAppearance.fromId("darkroom"))
        assertEquals(LuminousAppearance.EDITORIAL, LuminousAppearance.fromId(null))
        assertEquals(LuminousAppearance.EDITORIAL, LuminousAppearance.fromId(""))
        assertEquals(LuminousAppearance.EDITORIAL, LuminousAppearance.fromId("analog"))
        assertEquals(LuminousAppearance.EDITORIAL, LuminousAppearance.fromId("swiss"))
    }

    @Test
    fun `layout variants and dark flags match specification`() {
        assertFalse(LuminousAppearance.EDITORIAL.isDark)
        assertEquals(LuminousLayoutVariant.EDITORIAL, LuminousAppearance.EDITORIAL.layoutVariant)
        assertEquals(LuminousNavigationStyle.FLOATING_CAPSULE, LuminousAppearance.EDITORIAL.navigationStyle)

        assertFalse(LuminousAppearance.BOTANICAL.isDark)
        assertEquals(LuminousLayoutVariant.BENTO, LuminousAppearance.BOTANICAL.layoutVariant)
        assertEquals(LuminousNavigationStyle.SOFT_CAPSULE, LuminousAppearance.BOTANICAL.navigationStyle)

        assertTrue(LuminousAppearance.DARKROOM.isDark)
        assertEquals(LuminousLayoutVariant.DARKROOM, LuminousAppearance.DARKROOM.layoutVariant)
        assertEquals(LuminousNavigationStyle.MINIMAL_DARK, LuminousAppearance.DARKROOM.navigationStyle)
    }

    @Test
    fun `botanical and darkroom palette colors match exact hex tokens`() {
        assertEquals(Color(0xFFE9EDE5), BotanicalLuminousColors.paper)
        assertEquals(Color(0xFFF5F6F0), BotanicalLuminousColors.surface)
        assertEquals(Color(0xFFCFD9CA), BotanicalLuminousColors.moss)
        assertEquals(Color(0xFF344B41), BotanicalLuminousColors.forest)
        assertEquals(Color(0xFF263B30), BotanicalLuminousColors.ink)
        assertEquals(Color(0xFF526653), BotanicalLuminousColors.muted)
        assertEquals(Color(0xFF647567), BotanicalLuminousColors.tertiary)
        assertEquals(Color(0xFF718A70), BotanicalLuminousColors.filmBrown)
        assertEquals(Color(0xFFCBD3C8), BotanicalLuminousColors.divider)
        assertEquals(Color(0xFF18231D), BotanicalLuminousColors.cameraBackground)

        assertEquals(Color(0xFF151716), DarkroomLuminousColors.paper)
        assertEquals(Color(0xFF1E211F), DarkroomLuminousColors.surface)
        assertEquals(Color(0xFFB49A73), DarkroomLuminousColors.forest)
        assertEquals(Color(0xFF151716), DarkroomLuminousColors.onPrimary)
        assertEquals(Color(0xFFEEEDE5), DarkroomLuminousColors.ink)
        assertEquals(Color(0xFF9DA39A), DarkroomLuminousColors.muted)
        assertEquals(Color(0xFF777F76), DarkroomLuminousColors.tertiary)
        assertEquals(Color(0xFF343934), DarkroomLuminousColors.divider)
        assertEquals(Color(0xFF0E100F), DarkroomLuminousColors.cameraBackground)
    }

    @Test
    fun `shared design theme manifests match android appearance definitions`() {
        val themesDir = listOf(
            File("shared/design/themes"),
            File("../shared/design/themes"),
            File("../../shared/design/themes"),
        ).firstOrNull { it.isDirectory }
        requireNotNull(themesDir) { "shared/design/themes directory not found from ${File(".").absolutePath}" }

        val manifest = Json.parseToJsonElement(File(themesDir, "manifest.json").readText()).jsonObject
        assertEquals("editorial", manifest["defaultThemeId"]?.jsonPrimitive?.content)

        val botanicalJson = Json.parseToJsonElement(File(themesDir, "botanical.json").readText()).jsonObject
        val botanicalColors = botanicalJson["colors"]!!.jsonObject
        assertEquals("#E9EDE5", botanicalColors["background"]?.jsonPrimitive?.content)
        assertEquals("#F5F6F0", botanicalColors["surface"]?.jsonPrimitive?.content)
        assertEquals("#344B41", botanicalColors["primary"]?.jsonPrimitive?.content)
        assertEquals("#18231D", botanicalColors["cameraBackground"]?.jsonPrimitive?.content)

        val darkroomJson = Json.parseToJsonElement(File(themesDir, "darkroom.json").readText()).jsonObject
        val darkroomColors = darkroomJson["colors"]!!.jsonObject
        assertEquals("#151716", darkroomColors["background"]?.jsonPrimitive?.content)
        assertEquals("#1E211F", darkroomColors["surface"]?.jsonPrimitive?.content)
        assertEquals("#B49A73", darkroomColors["primary"]?.jsonPrimitive?.content)
        assertEquals("#0E100F", darkroomColors["cameraBackground"]?.jsonPrimitive?.content)
    }
}
