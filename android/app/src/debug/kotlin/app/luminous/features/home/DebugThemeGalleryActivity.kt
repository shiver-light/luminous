package app.luminous.features.home

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.dp
import app.luminous.core.storage.SharedAssetLoader
import app.luminous.designsystem.LuminousAppearance
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography
import app.luminous.models.PhotoPrompt
import app.luminous.models.ThemeType

/**
 * Debug-only theme visual gallery reusing production InspirationThemeRenderer
 * across all 14 theme types, Special inspiration, Full/Compact/Detail modes, and 3 appearances.
 */
class DebugThemeGalleryActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val prompts = runCatching { SharedAssetLoader(this).loadPrompts() }.getOrDefault(emptyList())
        val initialType = intent.getStringExtra("themeType")
        val initialMode = intent.getStringExtra("renderMode")
        val initialThemeId = intent.getStringExtra("appearanceId")
        val initialSpecial = intent.getBooleanExtra("special", false)

        setContent {
            DebugThemeGalleryScreen(
                prompts = prompts,
                initialTypeRaw = initialType,
                initialModeRaw = initialMode,
                initialAppearance = LuminousAppearance.fromId(initialThemeId),
                initialSpecial = initialSpecial,
            )
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun DebugThemeGalleryScreen(
    prompts: List<PhotoPrompt>,
    initialTypeRaw: String? = null,
    initialModeRaw: String? = null,
    initialAppearance: LuminousAppearance = LuminousAppearance.EDITORIAL,
    initialSpecial: Boolean = false,
) {
    var appearance by remember { mutableStateOf(initialAppearance) }
    var renderMode by remember {
        mutableStateOf(
            when (initialModeRaw?.uppercase()) {
                "COMPACT" -> ThemeRenderMode.COMPACT
                "DETAIL" -> ThemeRenderMode.DETAIL
                else -> ThemeRenderMode.FULL
            },
        )
    }
    var showSpecial by remember { mutableStateOf(initialSpecial) }
    var selectedType by remember {
        mutableStateOf(
            initialTypeRaw?.let { ThemeType.fromRaw(it) } ?: ThemeType.GEOMETRY,
        )
    }

    val activeTheme = remember(prompts, selectedType, showSpecial) {
        if (showSpecial) {
            prompts.firstOrNull { it.isSpecial == true } ?: prompts.firstOrNull()
        } else {
            prompts.firstOrNull { ThemeType.fromRaw(it.type) == selectedType && it.isSpecial != true }
                ?: prompts.firstOrNull { ThemeType.fromRaw(it.type) == selectedType }
                ?: prompts.firstOrNull()
        }
    }

    LuminousTheme(appearance = appearance) {
        val colors = LuminousTheme.colors
        Column(
            modifier = Modifier
                .fillMaxSize()
                .background(colors.paper)
                .windowInsetsPadding(WindowInsets.safeDrawing)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp, vertical = 16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                text = "INSPIRATION THEME · DEBUG GALLERY (${prompts.size})",
                style = LuminousTypography.eyebrow,
                color = colors.muted,
            )

            // Appearance switcher
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                LuminousAppearance.entries.forEach { item ->
                    val selected = item == appearance
                    Text(
                        text = item.englishName,
                        style = LuminousTypography.caption,
                        color = if (selected) colors.onPrimary else colors.ink,
                        modifier = Modifier
                            .clip(RoundedCornerShape(8.dp))
                            .background(if (selected) colors.forest else colors.surface)
                            .clickable { appearance = item }
                            .padding(horizontal = 10.dp, vertical = 6.dp),
                    )
                }
                ThemeRenderMode.entries.forEach { mode ->
                    val selected = mode == renderMode
                    Text(
                        text = mode.name,
                        style = LuminousTypography.caption,
                        color = if (selected) colors.onPrimary else colors.ink,
                        modifier = Modifier
                            .clip(RoundedCornerShape(8.dp))
                            .background(if (selected) colors.forest else colors.surface)
                            .clickable { renderMode = mode }
                            .padding(horizontal = 10.dp, vertical = 6.dp),
                    )
                }
            }

            // 14 types + Special
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                ThemeType.entries.forEach { t ->
                    val selected = !showSpecial && t == selectedType
                    Text(
                        text = t.chineseName,
                        style = LuminousTypography.caption,
                        color = if (selected) colors.onPrimary else colors.ink,
                        modifier = Modifier
                            .clip(RoundedCornerShape(6.dp))
                            .background(if (selected) colors.forest else colors.surface)
                            .clickable {
                                showSpecial = false
                                selectedType = t
                            }
                            .padding(horizontal = 8.dp, vertical = 4.dp),
                    )
                }
                Text(
                    text = "特别灵光",
                    style = LuminousTypography.caption,
                    color = if (showSpecial) colors.onPrimary else colors.filmBrown,
                    modifier = Modifier
                        .clip(RoundedCornerShape(6.dp))
                        .background(if (showSpecial) colors.filmBrown else colors.surface)
                        .clickable { showSpecial = true }
                        .padding(horizontal = 8.dp, vertical = 4.dp),
                )
            }

            LuminousDivider(subtle = true)

            if (activeTheme != null) {
                InspirationThemeRenderer(
                    theme = activeTheme,
                    mode = renderMode,
                    modifier = Modifier.fillMaxWidth(),
                )
            }

            Spacer(modifier = Modifier.height(16.dp))
        }
    }
}
