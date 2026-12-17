package app.luminous.designsystem

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import app.luminous.features.journal.TimeExceptionPolicy

@Composable
fun TimeMarks(
    count: Int,
    color: Color = LuminousTheme.colors.ink,
    opacity: Float = 0.25f,
    scale: Float = 1f,
    isToday: Boolean = true,
    isExportContext: Boolean = false,
    modifier: Modifier = Modifier,
) {
    if (!TimeExceptionPolicy.shouldShowTimeMarks || !isToday || isExportContext) return
    val clamped = count.coerceIn(0, TimeExceptionPolicy.maximumDailyUsage)
    if (clamped <= 0) return

    val dotDiameterDp = (1.75f * scale).dp
    val spacingDp = ((if (clamped > 5) 2.5f else 3.5f) * scale).dp
    val totalWidthDp = dotDiameterDp * clamped + spacingDp * (clamped - 1)
    val clampedAlpha = opacity.coerceIn(0.20f, 0.35f)
    val dotColor = color.copy(alpha = clampedAlpha)

    Canvas(
        modifier = modifier
            .width(totalWidthDp)
            .height(dotDiameterDp),
    ) {
        val diameterPx = dotDiameterDp.toPx()
        val radiusPx = diameterPx / 2f
        val spacingPx = spacingDp.toPx()
        val centerY = size.height / 2f
        for (i in 0 until clamped) {
            val centerX = radiusPx + i * (diameterPx + spacingPx)
            drawCircle(
                color = dotColor,
                radius = radiusPx,
                center = Offset(centerX, centerY),
            )
        }
    }
}
