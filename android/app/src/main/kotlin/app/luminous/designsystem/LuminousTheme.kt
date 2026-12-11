package app.luminous.designsystem

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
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
    val forest: Color,
    val ink: Color,
    val muted: Color,
    val divider: Color,
    val subtleDivider: Color,
    val toggleOn: Color,
    val danger: Color,
    val moss: Color,
    val pickerTile: Color,
    val filmBrown: Color = Color(0xFFB49A73),
    val filmSurface: Color = Color(0xFF222822),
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
    val medium: Dp = 16.dp
    val large: Dp = 24.dp
    val extraLarge: Dp = 32.dp
    val floatingBarClearance: Dp = 120.dp
}

object LuminousRadius {
    val small: Dp = 8.dp
    val medium: Dp = 16.dp
    val pill: Dp = 999.dp
}

object LuminousTypography {
    val brand = TextStyle(
        fontFamily = FontFamily.Serif,
        fontWeight = FontWeight.SemiBold,
        fontSize = 25.sp,
        lineHeight = 30.sp,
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
        fontSize = 28.sp,
        lineHeight = 36.sp,
    )
    val detailPrompt = TextStyle(
        fontFamily = FontFamily.Serif,
        fontWeight = FontWeight.Normal,
        fontSize = 22.sp,
        lineHeight = 28.sp,
    )
    val supporting = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Normal,
        fontSize = 15.sp,
        lineHeight = 21.sp,
    )
    val control = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Medium,
        fontSize = 17.sp,
        lineHeight = 22.sp,
    )
    val eyebrow = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Medium,
        fontSize = 12.sp,
        lineHeight = 16.sp,
        letterSpacing = 0.8.sp,
    )
}

val LocalLuminousColors = staticCompositionLocalOf { LightLuminousColors }

object LuminousTheme {
    val colors: LuminousColors
        @Composable get() = LocalLuminousColors.current
}

@Composable
fun LuminousDivider(modifier: Modifier = Modifier) {
    HorizontalDivider(
        modifier = modifier,
        thickness = 1.dp,
        color = LuminousTheme.colors.divider,
    )
}

@Composable
fun LuminousTheme(
    darkTheme: Boolean = isSystemInDarkTheme(),
    content: @Composable () -> Unit,
) {
    val colors = if (darkTheme) DarkLuminousColors else LightLuminousColors
    val materialScheme = if (darkTheme) {
        darkColorScheme(
            primary = colors.forest,
            onPrimary = colors.paper,
            background = colors.paper,
            onBackground = colors.ink,
            surface = colors.paper,
            onSurface = colors.ink,
            surfaceVariant = colors.moss,
            onSurfaceVariant = colors.muted,
            outline = colors.divider,
            error = colors.danger,
        )
    } else {
        lightColorScheme(
            primary = colors.forest,
            onPrimary = colors.paper,
            background = colors.paper,
            onBackground = colors.ink,
            surface = colors.paper,
            onSurface = colors.ink,
            surfaceVariant = colors.moss,
            onSurfaceVariant = colors.muted,
            outline = colors.divider,
            error = colors.danger,
        )
    }

    CompositionLocalProvider(LocalLuminousColors provides colors) {
        MaterialTheme(
            colorScheme = materialScheme,
            content = content,
        )
    }
}
