package app.luminous.features.settings

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.luminous.designsystem.BotanicalLuminousColors
import app.luminous.designsystem.DarkroomLuminousColors
import app.luminous.designsystem.LuminousAppearance
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousIcons
import app.luminous.designsystem.LuminousLayoutVariant
import app.luminous.designsystem.LuminousShapes
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTopBar
import app.luminous.designsystem.LuminousTypography

private val PREVIEW_TABS = listOf("首页", "日历", "档案")

@Composable
fun AppearanceScreen(
    viewModel: SettingsViewModel,
    onBack: () -> Unit,
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val colors = LuminousTheme.colors
    val selectedAppearance = state.settings.appearance
    var previewTab by remember { mutableIntStateOf(0) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.medium),
    ) {
        LuminousTopBar(onBack = onBack)

        Spacer(modifier = Modifier.height(LuminousSpacing.small))
        Text(text = "LUMINOUS / APPEARANCE", style = LuminousTypography.eyebrow, color = colors.muted)
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(text = "外观与布局", style = LuminousTypography.pageTitle, color = colors.ink)
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(
            text = "选择你喜欢的方式，观看每一天。",
            style = LuminousTypography.supporting,
            color = colors.muted,
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.large))

        // Live preview switcher
        Row(
            horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.large),
            modifier = Modifier.fillMaxWidth(),
        ) {
            PREVIEW_TABS.forEachIndexed { idx, label ->
                val active = previewTab == idx
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    modifier = Modifier
                        .clickable { previewTab = idx }
                        .padding(vertical = 4.dp),
                ) {
                    Text(
                        text = label,
                        style = LuminousTypography.control,
                        color = if (active) colors.forest else colors.muted,
                    )
                    Spacer(modifier = Modifier.height(4.dp))
                    Box(
                        modifier = Modifier
                            .width(24.dp)
                            .height(1.5.dp)
                            .background(if (active) colors.forest else androidx.compose.ui.graphics.Color.Transparent),
                    )
                }
            }
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.medium))

        // Large live preview of selected theme using fixed sample data
        LuminousTheme(appearance = selectedAppearance) {
            AppearanceLivePreviewCard(previewTab = previewTab)
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
        LuminousDivider(subtle = true)
        Spacer(modifier = Modifier.height(LuminousSpacing.large))

        // 3 Theme selector items
        Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium)) {
            LuminousAppearance.entries.forEach { option ->
                val isSelected = option == selectedAppearance
                Surface(
                    shape = RoundedCornerShape(LuminousTheme.metrics.cornerMedium),
                    color = colors.surface,
                    border = BorderStroke(
                        width = if (isSelected) 1.2.dp else 0.8.dp,
                        color = if (isSelected) colors.forest else colors.divider,
                    ),
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { viewModel.selectAppearance(option) },
                ) {
                    Row(
                        modifier = Modifier.padding(LuminousSpacing.medium),
                        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        AppearanceMiniLayoutThumb(appearance = option)

                        Column(
                            modifier = Modifier.weight(1f),
                            verticalArrangement = Arrangement.spacedBy(2.dp),
                        ) {
                            Text(
                                text = "${option.chineseName} / ${option.englishName}",
                                style = LuminousTypography.control,
                                color = colors.ink,
                            )
                            Text(
                                text = option.subtitle,
                                style = LuminousTypography.caption,
                                color = colors.muted,
                            )
                        }

                        if (isSelected) {
                            Icon(
                                imageVector = LuminousIcons.Check,
                                contentDescription = "已选中",
                                tint = colors.forest,
                                modifier = Modifier.size(18.dp),
                            )
                        }
                    }
                }
            }
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
    }
}

@Composable
private fun AppearanceLivePreviewCard(previewTab: Int) {
    val colors = LuminousTheme.colors
    val appearance = LuminousTheme.appearance
    val corner = LuminousTheme.metrics.cornerMedium

    Surface(
        shape = RoundedCornerShape(corner),
        color = colors.paper,
        border = BorderStroke(0.8.dp, colors.divider),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(
            modifier = Modifier.padding(LuminousSpacing.large),
            verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
        ) {
            when (previewTab) {
                0 -> {
                    // Sample Home preview (fixed sample data, never real user data)
                    Text(text = "Luminous.", style = LuminousTypography.section, color = colors.ink)
                    when (appearance.layoutVariant) {
                        LuminousLayoutVariant.BENTO -> {
                            Surface(
                                shape = RoundedCornerShape(16.dp),
                                color = colors.moss,
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Column(
                                    modifier = Modifier.padding(LuminousSpacing.medium),
                                    verticalArrangement = Arrangement.spacedBy(4.dp),
                                ) {
                                    Text(text = "POETRY / 诗意", style = LuminousTypography.eyebrow, color = colors.muted)
                                    Text(text = "光落下的地方", style = LuminousTypography.detailPrompt, color = colors.ink)
                                }
                            }
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
                            ) {
                                Surface(
                                    shape = RoundedCornerShape(12.dp),
                                    color = colors.surface,
                                    modifier = Modifier.weight(1f),
                                ) {
                                    Text(
                                        text = "今日快门 · 可用",
                                        style = LuminousTypography.caption,
                                        color = colors.muted,
                                        modifier = Modifier.padding(LuminousSpacing.compact),
                                    )
                                }
                                Surface(
                                    shape = RoundedCornerShape(12.dp),
                                    color = colors.forest,
                                    modifier = Modifier.weight(1f),
                                ) {
                                    Text(
                                        text = "前往拍摄",
                                        style = LuminousTypography.caption,
                                        color = colors.onPrimary,
                                        modifier = Modifier.padding(LuminousSpacing.compact),
                                    )
                                }
                            }
                        }
                        LuminousLayoutVariant.DARKROOM -> {
                            Text(text = "POETRY / 诗意", style = LuminousTypography.eyebrow, color = colors.forest)
                            Text(text = "光落下的地方", style = LuminousTypography.detailPrompt, color = colors.ink)
                            LuminousDivider(subtle = true)
                            Text(text = "前往拍摄  ↗", style = LuminousTypography.control, color = colors.forest)
                        }
                        LuminousLayoutVariant.EDITORIAL -> {
                            Text(text = "POETRY / 诗意", style = LuminousTypography.eyebrow, color = colors.muted)
                            Text(text = "光落下的地方", style = LuminousTypography.detailPrompt, color = colors.ink)
                            LuminousDivider(subtle = true)
                            Surface(
                                shape = LuminousShapes.pill,
                                color = colors.forest,
                            ) {
                                Text(
                                    text = "前往拍摄",
                                    style = LuminousTypography.caption,
                                    color = colors.onPrimary,
                                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
                                )
                            }
                        }
                    }
                }
                1 -> {
                    // Sample Calendar preview
                    Text(text = "2026 年 12 月", style = LuminousTypography.section, color = colors.ink)
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                    ) {
                        listOf("9", "10", "11", "12", "13").forEach { day ->
                            val isToday = day == "11"
                            Box(
                                modifier = Modifier
                                    .size(28.dp)
                                    .clip(CircleShape)
                                    .background(if (isToday) colors.forest else androidx.compose.ui.graphics.Color.Transparent),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    text = day,
                                    style = LuminousTypography.eyebrow,
                                    color = if (isToday) colors.onPrimary else colors.ink,
                                )
                            }
                        }
                    }
                }
                else -> {
                    // Sample Archive preview
                    Text(text = "NO. 001 · MOMENT ARCHIVE", style = LuminousTypography.eyebrow, color = colors.forest)
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(text = "16:40", style = LuminousTypography.detailPrompt, color = colors.ink)
                            Text(text = "GOLDEN HOUR", style = LuminousTypography.caption, color = colors.muted)
                        }
                        Column(modifier = Modifier.weight(1f)) {
                            Text(text = "蛾眉月", style = LuminousTypography.detailPrompt, color = colors.ink)
                            Text(text = "SX-70 · ISO 160", style = LuminousTypography.caption, color = colors.muted)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun AppearanceMiniLayoutThumb(appearance: LuminousAppearance) {
    val bg: androidx.compose.ui.graphics.Color
    val surface: androidx.compose.ui.graphics.Color
    val accent: androidx.compose.ui.graphics.Color
    when (appearance) {
        LuminousAppearance.EDITORIAL -> {
            bg = androidx.compose.ui.graphics.Color(0xFFF8F7F4)
            surface = androidx.compose.ui.graphics.Color(0xFFF0F1EC)
            accent = androidx.compose.ui.graphics.Color(0xFF222C25)
        }
        LuminousAppearance.BOTANICAL -> {
            bg = BotanicalLuminousColors.paper
            surface = BotanicalLuminousColors.moss
            accent = BotanicalLuminousColors.forest
        }
        LuminousAppearance.DARKROOM -> {
            bg = DarkroomLuminousColors.paper
            surface = DarkroomLuminousColors.moss
            accent = DarkroomLuminousColors.forest
        }
    }

    Surface(
        shape = RoundedCornerShape(8.dp),
        color = bg,
        border = BorderStroke(0.6.dp, accent.copy(alpha = 0.25f)),
        modifier = Modifier.size(width = 52.dp, height = 64.dp),
    ) {
        Column(
            modifier = Modifier.padding(6.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Box(
                modifier = Modifier
                    .width(20.dp)
                    .height(3.dp)
                    .background(accent),
            )
            when (appearance.layoutVariant) {
                LuminousLayoutVariant.BENTO -> {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .weight(1f)
                            .clip(RoundedCornerShape(4.dp))
                            .background(surface),
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .height(10.dp)
                                .clip(RoundedCornerShape(3.dp))
                                .background(surface),
                        )
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .height(10.dp)
                                .clip(RoundedCornerShape(3.dp))
                                .background(accent),
                        )
                    }
                }
                LuminousLayoutVariant.DARKROOM -> {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .weight(1f)
                            .background(surface),
                    )
                    Box(
                        modifier = Modifier
                            .width(14.dp)
                            .height(2.dp)
                            .background(accent),
                    )
                }
                LuminousLayoutVariant.EDITORIAL -> {
                    Spacer(modifier = Modifier.height(4.dp))
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(2.dp)
                            .background(accent.copy(alpha = 0.6f)),
                    )
                    Box(
                        modifier = Modifier
                            .width(26.dp)
                            .height(2.dp)
                            .background(accent.copy(alpha = 0.35f)),
                    )
                    Spacer(modifier = Modifier.weight(1f))
                    Box(
                        modifier = Modifier
                            .width(18.dp)
                            .height(6.dp)
                            .clip(CircleShape)
                            .background(accent),
                    )
                }
            }
        }
    }
}
