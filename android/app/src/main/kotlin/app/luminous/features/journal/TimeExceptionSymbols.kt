package app.luminous.features.journal

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlin.math.min

/**
 * Shared vector symbols matching the exact normalized coordinates of iOS
 * TimeExceptionHourglass, TimeExceptionSignature, TimeExceptionRewindClock,
 * and TimeExceptionSerendipityStar.
 */
@Composable
fun TimeExceptionHourglassIcon(
    tint: Color,
    modifier: Modifier = Modifier,
    strokeWidth: Dp = 1.35.dp,
) {
    Canvas(modifier = modifier.size(26.dp)) {
        val w = size.width
        val h = size.height
        val path = Path().apply {
            moveTo(w * 0.20f, h * 0.10f)
            lineTo(w * 0.80f, h * 0.10f)
            moveTo(w * 0.20f, h * 0.90f)
            lineTo(w * 0.80f, h * 0.90f)
            moveTo(w * 0.25f, h * 0.15f)
            lineTo(w * 0.50f, h * 0.50f)
            lineTo(w * 0.75f, h * 0.85f)
            moveTo(w * 0.75f, h * 0.15f)
            lineTo(w * 0.50f, h * 0.50f)
            lineTo(w * 0.25f, h * 0.85f)
            moveTo(w * 0.48f, h * 0.62f)
            lineTo(w * 0.52f, h * 0.62f)
            moveTo(w * 0.39f, h * 0.80f)
            lineTo(w * 0.61f, h * 0.80f)
        }
        drawPath(
            path = path,
            color = tint,
            style = Stroke(
                width = strokeWidth.toPx(),
                cap = StrokeCap.Round,
                join = StrokeJoin.Round,
            ),
        )
    }
}

@Composable
fun TimeExceptionSignatureL(
    tint: Color,
    modifier: Modifier = Modifier,
    strokeWidth: Dp = 1.35.dp,
) {
    Canvas(
        modifier = modifier
            .size(width = 42.dp, height = 30.dp)
            .semantics { contentDescription = "L" },
    ) {
        val w = size.width
        val h = size.height
        val path = Path().apply {
            moveTo(w * 0.56f, h * 0.13f)
            cubicTo(
                w * 0.49f, h * 0.01f,
                w * 0.29f, h * 0.00f,
                w * 0.26f, h * 0.18f,
            )
            cubicTo(
                w * 0.23f, h * 0.29f,
                w * 0.35f, h * 0.31f,
                w * 0.38f, h * 0.26f,
            )
            cubicTo(
                w * 0.43f, h * 0.42f,
                w * 0.35f, h * 0.69f,
                w * 0.30f, h * 0.78f,
            )
            cubicTo(
                w * 0.27f, h * 0.85f,
                w * 0.19f, h * 0.83f,
                w * 0.24f, h * 0.82f,
            )
            cubicTo(
                w * 0.35f, h * 1.00f,
                w * 0.70f, h * 0.69f,
                w * 0.88f, h * 0.77f,
            )
        }
        drawPath(
            path = path,
            color = tint,
            style = Stroke(
                width = strokeWidth.toPx(),
                cap = StrokeCap.Round,
                join = StrokeJoin.Round,
            ),
        )
    }
}

@Composable
fun TimeExceptionRewindIcon(
    tint: Color,
    modifier: Modifier = Modifier,
    strokeWidth: Dp = 1.3.dp,
) {
    Canvas(modifier = modifier.size(22.dp)) {
        val w = size.width
        val h = size.height
        val cx = w * 0.51f
        val cy = h * 0.52f
        val r = w * 0.34f
        val path = Path().apply {
            // Counter-clockwise arc matching SwiftUI addArc(-65° -> 205°, clockwise: false in Y-down)
            arcTo(
                rect = Rect(cx - r, cy - r, cx + r, cy + r),
                startAngleDegrees = -65f,
                sweepAngleDegrees = 270f,
                forceMoveTo = true,
            )
            moveTo(w * 0.18f, h * 0.21f)
            lineTo(w * 0.17f, h * 0.42f)
            lineTo(w * 0.38f, h * 0.39f)
            moveTo(cx, cy)
            lineTo(w * 0.51f, h * 0.31f)
            moveTo(cx, cy)
            lineTo(w * 0.64f, h * 0.59f)
        }
        drawPath(
            path = path,
            color = tint,
            style = Stroke(
                width = strokeWidth.toPx(),
                cap = StrokeCap.Round,
                join = StrokeJoin.Round,
            ),
        )
    }
}

@Composable
fun TimeExceptionSerendipityStarIcon(
    tint: Color,
    modifier: Modifier = Modifier,
    strokeWidth: Dp = 1.3.dp,
) {
    Canvas(modifier = modifier.size(22.dp)) {
        val cx = size.width / 2f
        val cy = size.height / 2f
        val r = min(size.width, size.height) * 0.43f
        val s = r * 0.18f
        val path = Path().apply {
            moveTo(cx, cy - r)
            lineTo(cx + s, cy - s)
            lineTo(cx + r, cy)
            lineTo(cx + s, cy + s)
            lineTo(cx, cy + r)
            lineTo(cx - s, cy + s)
            lineTo(cx - r, cy)
            lineTo(cx - s, cy - s)
            close()
        }
        drawPath(
            path = path,
            color = tint,
            style = Stroke(
                width = strokeWidth.toPx(),
                cap = StrokeCap.Round,
                join = StrokeJoin.Round,
            ),
        )
    }
}
