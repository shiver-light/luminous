package app.luminous.designsystem

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

enum class LuminousLayoutVariant {
    EDITORIAL,
    BENTO,
    DARKROOM,
}

enum class LuminousNavigationStyle {
    FLOATING_CAPSULE,
    SOFT_CAPSULE,
    MINIMAL_DARK,
}

enum class LuminousAppearance(
    val id: String,
    val chineseName: String,
    val englishName: String,
    val subtitle: String,
    val isDark: Boolean,
    val layoutVariant: LuminousLayoutVariant,
    val navigationStyle: LuminousNavigationStyle,
) {
    EDITORIAL(
        id = "editorial",
        chineseName = "经典杂志",
        englishName = "Editorial",
        subtitle = "暖白纸张与深森绿，克制留白。",
        isDark = false,
        layoutVariant = LuminousLayoutVariant.EDITORIAL,
        navigationStyle = LuminousNavigationStyle.FLOATING_CAPSULE,
    ),
    BOTANICAL(
        id = "botanical",
        chineseName = "苔绿",
        englishName = "Botanical",
        subtitle = "自然苔绿与轻量 Bento 模块布局。",
        isDark = false,
        layoutVariant = LuminousLayoutVariant.BENTO,
        navigationStyle = LuminousNavigationStyle.SOFT_CAPSULE,
    ),
    DARKROOM(
        id = "darkroom",
        chineseName = "暗房",
        englishName = "Darkroom",
        subtitle = "炭黑展厅与香槟金，沉浸观片。",
        isDark = true,
        layoutVariant = LuminousLayoutVariant.DARKROOM,
        navigationStyle = LuminousNavigationStyle.MINIMAL_DARK,
    );

    companion object {
        fun fromId(id: String?): LuminousAppearance =
            entries.firstOrNull { it.id == id } ?: EDITORIAL
    }
}

val BotanicalLuminousColors = LuminousColors(
    paper = Color(0xFFE9EDE5),
    surface = Color(0xFFF5F6F0),
    forest = Color(0xFF344B41),
    onPrimary = Color(0xFFF5F6F0),
    ink = Color(0xFF263B30),
    muted = Color(0xFF526653),
    tertiary = Color(0xFF647567),
    divider = Color(0xFFCBD3C8),
    subtleDivider = Color(0xFFD5DDD2),
    toggleOn = Color(0xFF344B41),
    danger = Color(0xFFA35445),
    moss = Color(0xFFCFD9CA),
    pickerTile = Color(0xFFCFD9CA),
    filmBrown = Color(0xFF718A70),
    filmSurface = Color(0xFF18231D),
    cameraBackground = Color(0xFF18231D),
    navigationBackground = Color(0xFFF5F6F0),
    dialogBackground = Color(0xFFF5F6F0),
    disabled = Color(0xFFAEB8AC),
)

val DarkroomLuminousColors = LuminousColors(
    paper = Color(0xFF151716),
    surface = Color(0xFF1E211F),
    forest = Color(0xFFB49A73),
    onPrimary = Color(0xFF151716),
    ink = Color(0xFFEEEDE5),
    muted = Color(0xFF9DA39A),
    tertiary = Color(0xFF777F76),
    divider = Color(0xFF343934),
    subtleDivider = Color(0xFF272D28),
    toggleOn = Color(0xFFB49A73),
    danger = Color(0xFFD67665),
    moss = Color(0xFF272D28),
    pickerTile = Color(0xFF272D28),
    filmBrown = Color(0xFFB49A73),
    filmSurface = Color(0xFF0E100F),
    cameraBackground = Color(0xFF0E100F),
    navigationBackground = Color(0xFF1E211F),
    dialogBackground = Color(0xFF1E211F),
    disabled = Color(0xFF4C534C),
)

data class LuminousThemeMetrics(
    val cornerSmall: Dp,
    val cornerMedium: Dp,
    val cornerDialog: Dp,
    val sectionGap: Dp,
)

fun metricsForAppearance(appearance: LuminousAppearance): LuminousThemeMetrics = when (appearance) {
    LuminousAppearance.EDITORIAL -> LuminousThemeMetrics(
        cornerSmall = 8.dp,
        cornerMedium = 12.dp,
        cornerDialog = 20.dp,
        sectionGap = 24.dp,
    )
    LuminousAppearance.BOTANICAL -> LuminousThemeMetrics(
        cornerSmall = 12.dp,
        cornerMedium = 18.dp,
        cornerDialog = 22.dp,
        sectionGap = 16.dp,
    )
    LuminousAppearance.DARKROOM -> LuminousThemeMetrics(
        cornerSmall = 8.dp,
        cornerMedium = 10.dp,
        cornerDialog = 18.dp,
        sectionGap = 24.dp,
    )
}
