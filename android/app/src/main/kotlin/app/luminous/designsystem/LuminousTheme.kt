package app.luminous.designsystem

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.outlined.AutoAwesome
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.NorthEast
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material.icons.outlined.Tune
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

@Immutable
data class LuminousColors(
    val paper: Color,
    val surface: Color = paper,
    val forest: Color,
    val onPrimary: Color = paper,
    val ink: Color,
    val muted: Color,
    val tertiary: Color = muted,
    val divider: Color,
    val subtleDivider: Color,
    val toggleOn: Color,
    val danger: Color,
    val moss: Color,
    val pickerTile: Color,
    val filmBrown: Color = Color(0xFFB49A73),
    val filmSurface: Color = Color(0xFF222822),
    val cameraBackground: Color = Color(0xFF0C0D0C),
    val navigationBackground: Color = paper,
    val dialogBackground: Color = paper,
    val disabled: Color = Color(0xFFC5C9BE),
)

object LuminousCameraColors {
    val background = Color(0xFF0C0D0C)
    val primaryText = Color(0xFFF4F3ED)
    val shutter = Color(0xFFF4F3ED)
    val secondaryText = Color(0xFF919A92)
    val accent = Color(0xFFE3C28C)
    val divider = Color(0xFF343A34)
    val unselected = Color(0xFF788278)
}

object LuminousArchiveColors {
    val champagneGold = Color(0xFFA78A56)
}

private val LightLuminousColors = LuminousColors(
    paper = Color(0xFFF8F7F4),
    forest = Color(0xFF222C25),
    ink = Color(0xFF222822),
    muted = Color(0xFF858E80),
    divider = Color(0xFFDADDD4),
    subtleDivider = Color(0xFFE5E4DE),
    toggleOn = Color(0xFF344B41),
    danger = Color(0xFFA35445),
    moss = Color(0xFFF0F1EC),
    pickerTile = Color(0xFFF0F1EC),
)

private val DarkLuminousColors = LuminousColors(
    paper = Color(0xFF151A17),
    forest = Color(0xFFDDE5D9),
    ink = Color(0xFFEEF0EB),
    muted = Color(0xFFA9B5A7),
    divider = Color(0xFF3A443B),
    subtleDivider = Color(0xFF2C342D),
    toggleOn = Color(0xFF4A6B5D),
    danger = Color(0xFFD67665),
    moss = Color(0xFF242D26),
    pickerTile = Color(0xFF3E453F),
)

object LuminousSpacing {
    val unit: Dp = 4.dp
    val small: Dp = 8.dp
    val compact: Dp = 12.dp
    val medium: Dp = 16.dp
    val large: Dp = 24.dp
    val extraLarge: Dp = 32.dp
    val floatingBarClearance: Dp = 108.dp
}

object LuminousRadius {
    val small: Dp = 8.dp
    val medium: Dp = 12.dp
    val dialog: Dp = 20.dp
    val pill: Dp = 999.dp
}

object LuminousShapes {
    val card = RoundedCornerShape(LuminousRadius.medium)
    val control = RoundedCornerShape(LuminousRadius.small)
    val dialog = RoundedCornerShape(LuminousRadius.dialog)
    val pill = RoundedCornerShape(LuminousRadius.pill)
}

object LuminousMotion {
    const val STANDARD_MS = 180
    const val DIALOG_MS = 240
    const val FILM_SWITCH_MS = 180
}

object LuminousIcons {
    val Back = Icons.AutoMirrored.Rounded.ArrowBack
    val Prev = Icons.AutoMirrored.Rounded.KeyboardArrowLeft
    val Next = Icons.AutoMirrored.Rounded.KeyboardArrowRight
    val Settings = Icons.Outlined.Settings
    val Inspiration = Icons.Outlined.AutoAwesome
    val Journal = Icons.Outlined.CalendarMonth
    val Share = Icons.Outlined.Share
    val Tune = Icons.Outlined.Tune
    val Delete = Icons.Outlined.Delete
    val ArrowUpRight = Icons.Outlined.NorthEast
    val Check = Icons.Rounded.Check
    val iconSize: Dp = 20.dp
}

object LuminousTypography {
    val brand = TextStyle(
        fontFamily = FontFamily.Serif,
        fontWeight = FontWeight.SemiBold,
        fontSize = 32.sp,
        lineHeight = 36.sp,
    )
    val pageTitle = TextStyle(
        fontFamily = FontFamily.Serif,
        fontWeight = FontWeight.Medium,
        fontSize = 28.sp,
        lineHeight = 34.sp,
    )
    val section = TextStyle(
        fontFamily = FontFamily.Serif,
        fontWeight = FontWeight.Medium,
        fontSize = 22.sp,
        lineHeight = 28.sp,
    )
    val prompt = TextStyle(
        fontFamily = FontFamily.Serif,
        fontWeight = FontWeight.Normal,
        fontSize = 32.sp,
        lineHeight = 42.sp,
    )
    val promptSpecial = TextStyle(
        fontFamily = FontFamily.Serif,
        fontWeight = FontWeight.Normal,
        fontSize = 36.sp,
        lineHeight = 46.sp,
    )
    val detailPrompt = TextStyle(
        fontFamily = FontFamily.Serif,
        fontWeight = FontWeight.Normal,
        fontSize = 22.sp,
        lineHeight = 30.sp,
    )
    val supporting = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Normal,
        fontSize = 15.sp,
        lineHeight = 22.sp,
    )
    val caption = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Normal,
        fontSize = 13.sp,
        lineHeight = 18.sp,
    )
    val control = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Medium,
        fontSize = 16.sp,
        lineHeight = 22.sp,
    )
    val eyebrow = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Medium,
        fontSize = 11.sp,
        lineHeight = 15.sp,
        letterSpacing = 1.2.sp,
    )
    val mono = TextStyle(
        fontFamily = FontFamily.Monospace,
        fontWeight = FontWeight.Normal,
        fontSize = 11.sp,
        lineHeight = 15.sp,
    )
}

val LocalLuminousColors = staticCompositionLocalOf { LightLuminousColors }
val LocalLuminousAppearance = staticCompositionLocalOf { LuminousAppearance.EDITORIAL }
val LocalLuminousMetrics = staticCompositionLocalOf { metricsForAppearance(LuminousAppearance.EDITORIAL) }

object LuminousTheme {
    val colors: LuminousColors
        @Composable get() = LocalLuminousColors.current

    val appearance: LuminousAppearance
        @Composable get() = LocalLuminousAppearance.current

    val metrics: LuminousThemeMetrics
        @Composable get() = LocalLuminousMetrics.current
}

@Composable
fun LuminousTheme(
    appearance: LuminousAppearance = LuminousAppearance.EDITORIAL,
    darkTheme: Boolean = isSystemInDarkTheme(),
    content: @Composable () -> Unit,
) {
    val colors = when (appearance) {
        LuminousAppearance.EDITORIAL -> if (darkTheme) DarkLuminousColors else LightLuminousColors
        LuminousAppearance.BOTANICAL -> BotanicalLuminousColors
        LuminousAppearance.DARKROOM -> DarkroomLuminousColors
    }
    val useDarkScheme = appearance.isDark || (appearance == LuminousAppearance.EDITORIAL && darkTheme)
    val metrics = metricsForAppearance(appearance)

    val materialScheme = if (useDarkScheme) {
        darkColorScheme(
            primary = colors.forest,
            onPrimary = colors.onPrimary,
            background = colors.paper,
            onBackground = colors.ink,
            surface = colors.surface,
            onSurface = colors.ink,
            surfaceVariant = colors.moss,
            onSurfaceVariant = colors.muted,
            outline = colors.divider,
            error = colors.danger,
        )
    } else {
        lightColorScheme(
            primary = colors.forest,
            onPrimary = colors.onPrimary,
            background = colors.paper,
            onBackground = colors.ink,
            surface = colors.surface,
            onSurface = colors.ink,
            surfaceVariant = colors.moss,
            onSurfaceVariant = colors.muted,
            outline = colors.divider,
            error = colors.danger,
        )
    }

    CompositionLocalProvider(
        LocalLuminousColors provides colors,
        LocalLuminousAppearance provides appearance,
        LocalLuminousMetrics provides metrics,
    ) {
        MaterialTheme(
            colorScheme = materialScheme,
            content = content,
        )
    }
}
