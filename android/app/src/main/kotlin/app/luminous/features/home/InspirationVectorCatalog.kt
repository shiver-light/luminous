package app.luminous.features.home

import androidx.compose.foundation.Canvas
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin

/**
 * Normalized vector drawings for all 27 Geometry keys, 6 Perspective directions,
 * 3 Constraint glyphs, and 50 Object keys matching iOS EditorialDesignSystem.
 */
object InspirationVectorCatalog {

    fun DrawScope.drawGeometry(
        name: String,
        strokeColor: Color,
        strokeWidthPx: Float,
    ) {
        val w = size.width
        val h = size.height
        val stroke = Stroke(width = strokeWidthPx, cap = StrokeCap.Round, join = StrokeJoin.Round)
        val path = Path()

        fun line(x1: Float, y1: Float, x2: Float, y2: Float) {
            path.moveTo(x1, y1)
            path.lineTo(x2, y2)
        }

        when (name) {
            "circle" -> {
                val d = min(w, h) * 0.76f
                path.addOval(Rect((w - d) / 2f, (h - d) / 2f, (w + d) / 2f, (h + d) / 2f))
            }
            "openCircle" -> {
                val r = min(w, h) * 0.38f
                path.addArc(
                    oval = Rect(w / 2f - r, h / 2f - r, w / 2f + r, h / 2f + r),
                    startAngleDegrees = 30f,
                    sweepAngleDegrees = 285f,
                )
            }
            "golden" -> {
                path.addRect(Rect(w * 0.12f, h * 0.12f, w * 0.88f, h * 0.88f))
                line(w * 0.618f, h * 0.12f, w * 0.618f, h * 0.88f)
                line(w * 0.12f, h * 0.59f, w * 0.618f, h * 0.59f)
            }
            "triangle" -> {
                path.moveTo(w / 2f, h * 0.08f)
                path.lineTo(w * 0.92f, h * 0.88f)
                path.lineTo(w * 0.08f, h * 0.88f)
                path.close()
            }
            "square", "rectangle", "frame", "border", "empty" -> {
                path.addRect(Rect(w * 0.15f, h * 0.15f, w * 0.85f, h * 0.85f))
                if (name == "frame") {
                    path.addRect(Rect(w * 0.29f, h * 0.29f, w * 0.71f, h * 0.71f))
                }
            }
            "parallel", "diagonal", "horizontal" -> {
                val horizontal = name == "horizontal"
                for (i in 0 until 3) {
                    val p = (i + 1) / 4f
                    if (horizontal) {
                        line(0f, h * p, w, h * p)
                    } else {
                        line(w * p, 0f, w * (p + 0.25f), h)
                    }
                }
            }
            "cross" -> {
                line(w * 0.15f, h * 0.2f, w * 0.85f, h * 0.8f)
                line(w * 0.8f, h * 0.15f, w * 0.2f, h * 0.85f)
            }
            "mirror" -> {
                line(w / 2f, 0f, w / 2f, h)
                path.addOval(Rect(w * 0.10f, h * 0.28f, w * 0.33f, h * 0.72f))
                path.addOval(Rect(w * 0.67f, h * 0.28f, w * 0.90f, h * 0.72f))
            }
            "rings", "repeat", "overlap" -> {
                for (i in 0 until 3) {
                    val d = min(w, h) * (0.82f - i * 0.23f)
                    path.addOval(Rect((w - d) / 2f, (h - d) / 2f, (w + d) / 2f, (h + d) / 2f))
                }
            }
            "grid", "thirds" -> {
                for (i in 1..2) {
                    val p = i / 3f
                    line(w * p, 0f, w * p, h)
                    line(0f, h * p, w, h * p)
                }
            }
            "radial" -> {
                for (i in 0 until 8) {
                    val a = i * PI / 4.0
                    line(
                        w / 2f,
                        h / 2f,
                        w / 2f + (cos(a) * w * 0.43f).toFloat(),
                        h / 2f + (sin(a) * h * 0.43f).toFloat(),
                    )
                }
            }
            "spiral" -> {
                for (step in 0..80) {
                    val angle = step * PI / 12.0
                    val radius = (step / 80f) * min(w, h) * 0.43f
                    val px = w / 2f + (cos(angle) * radius).toFloat()
                    val py = h / 2f + (sin(angle) * radius).toFloat()
                    if (step == 0) path.moveTo(px, py) else path.lineTo(px, py)
                }
            }
            "wave", "curve", "arc" -> {
                path.moveTo(w * 0.08f, h * 0.72f)
                path.cubicTo(
                    w * 0.38f, -h * 0.10f,
                    w * 0.60f, h * 1.10f,
                    w * 0.92f, h * 0.30f,
                )
            }
            "steps" -> {
                path.moveTo(0f, h * 0.8f)
                path.lineTo(w * 0.3f, h * 0.8f)
                path.lineTo(w * 0.3f, h * 0.55f)
                path.lineTo(w * 0.6f, h * 0.55f)
                path.lineTo(w * 0.6f, h * 0.3f)
                path.lineTo(w, h * 0.3f)
            }
            "path" -> {
                path.moveTo(w * 0.35f, h)
                path.lineTo(w * 0.44f, 0f)
                path.lineTo(w * 0.56f, 0f)
                path.lineTo(w * 0.65f, h)
            }
            "zigzag" -> {
                path.moveTo(0f, h * 0.7f)
                path.lineTo(w * 0.25f, h * 0.25f)
                path.lineTo(w * 0.5f, h * 0.7f)
                path.lineTo(w * 0.75f, h * 0.25f)
                path.lineTo(w, h * 0.7f)
            }
            "points" -> {
                val r = maxOf(strokeWidthPx, 3f)
                for (i in 0 until 3) {
                    val cx = w * (i + 1) / 4f
                    drawCircle(color = strokeColor, radius = r, center = Offset(cx, h / 2f))
                }
                return
            }
            else -> {
                path.moveTo(w * 0.10f, h * 0.15f)
                path.lineTo(w * 0.36f, h * 0.75f)
                path.lineTo(w * 0.66f, h * 0.38f)
                path.lineTo(w * 0.90f, h * 0.85f)
            }
        }
        drawPath(path = path, color = strokeColor, style = stroke)
    }

    fun DrawScope.drawViewfinder(
        color: Color,
        strokeWidthPx: Float,
        scale: Float = 0.52f,
    ) {
        val m = min(size.width, size.height) * scale
        val left = (size.width - m) / 2f
        val top = (size.height - m) / 2f
        val right = left + m
        val bottom = top + m
        val corner = m * 0.24f
        val stroke = Stroke(width = strokeWidthPx, cap = StrokeCap.Round, join = StrokeJoin.Round)
        val p = Path().apply {
            moveTo(left, top + corner); lineTo(left, top); lineTo(left + corner, top)
            moveTo(right - corner, top); lineTo(right, top); lineTo(right, top + corner)
            moveTo(right, bottom - corner); lineTo(right, bottom); lineTo(right - corner, bottom)
            moveTo(left + corner, bottom); lineTo(left, bottom); lineTo(left, bottom - corner)
        }
        drawPath(p, color = color, style = stroke)
    }

    fun DrawScope.drawDirectionArrow(
        style: String,
        color: Color,
        strokeWidthPx: Float,
    ) {
        val cx = size.width * 0.78f
        val cy = size.height * 0.26f
        val r = min(size.width, size.height) * 0.10f
        val angleRad = when (style) {
            "up" -> -PI / 2.0
            "down" -> PI / 2.0
            "left" -> PI
            "right" -> 0.0
            else -> -PI / 4.0
        }
        val cosA = cos(angleRad).toFloat()
        val sinA = sin(angleRad).toFloat()
        val start = Offset(cx - cosA * r, cy - sinA * r)
        val tip = Offset(cx + cosA * r, cy + sinA * r)
        val wingLen = r * 0.65f
        val leftWing = Offset(
            tip.x - wingLen * cos(angleRad - 0.65).toFloat(),
            tip.y - wingLen * sin(angleRad - 0.65).toFloat(),
        )
        val rightWing = Offset(
            tip.x - wingLen * cos(angleRad + 0.65).toFloat(),
            tip.y - wingLen * sin(angleRad + 0.65).toFloat(),
        )
        val p = Path().apply {
            moveTo(start.x, start.y); lineTo(tip.x, tip.y)
            moveTo(leftWing.x, leftWing.y); lineTo(tip.x, tip.y); lineTo(rightWing.x, rightWing.y)
        }
        drawPath(p, color = color, style = Stroke(width = strokeWidthPx, cap = StrokeCap.Round, join = StrokeJoin.Round))
    }

    fun DrawScope.drawObjectGlyph(
        name: String,
        color: Color,
        strokeWidthPx: Float,
    ) {
        val w = size.width
        val h = size.height
        val stroke = Stroke(width = strokeWidthPx, cap = StrokeCap.Round, join = StrokeJoin.Round)
        val path = Path()

        when (name) {
            // 5 exact iOS CustomObjectArtwork paths
            "shell" -> {
                path.moveTo(w * 0.5f, h * 0.86f)
                path.quadraticBezierTo(0f, h * 0.1f, w * 0.12f, h * 0.54f)
                path.quadraticBezierTo(w * 0.5f, -h * 0.04f, w * 0.88f, h * 0.54f)
                path.quadraticBezierTo(w, h * 0.1f, w * 0.5f, h * 0.86f)
                listOf(0.3f, 0.5f, 0.7f).forEach { x ->
                    path.moveTo(w * 0.5f, h * 0.82f)
                    path.lineTo(w * x, h * 0.28f)
                }
            }
            "feather" -> {
                path.moveTo(w * 0.22f, h * 0.9f)
                path.quadraticBezierTo(w * 0.36f, h * 0.38f, w * 0.78f, h * 0.12f)
                path.quadraticBezierTo(w * 0.96f, h * 0.55f, w * 0.22f, h * 0.9f)
                path.moveTo(w * 0.12f, h)
                path.lineTo(w * 0.72f, h * 0.24f)
            }
            "bridge" -> {
                path.moveTo(0f, h * 0.42f); path.lineTo(w, h * 0.42f)
                path.moveTo(w * 0.08f, h * 0.84f); path.lineTo(w * 0.08f, h * 0.42f)
                path.moveTo(w * 0.92f, h * 0.84f); path.lineTo(w * 0.92f, h * 0.42f)
                path.moveTo(w * 0.08f, h * 0.84f)
                path.quadraticBezierTo(w * 0.5f, h * 0.1f, w * 0.92f, h * 0.84f)
            }
            "broom" -> {
                path.moveTo(w * 0.68f, h * 0.08f)
                path.lineTo(w * 0.38f, h * 0.72f)
                path.lineTo(w * 0.16f, h * 0.87f)
                path.quadraticBezierTo(w * 0.35f, h * 1.05f, w * 0.58f, h * 0.95f)
                path.lineTo(w * 0.38f, h * 0.72f)
                listOf(0.0f, 0.1f, 0.2f).forEach { off ->
                    path.moveTo(w * (0.22f + off), h * 0.82f)
                    path.lineTo(w * (0.18f + off), h * 0.96f)
                }
            }
            "scarf" -> {
                path.moveTo(w * 0.18f, h * 0.7f)
                path.quadraticBezierTo(w * 0.26f, h * 0.1f, w * 0.75f, h * 0.38f)
                path.lineTo(w * 0.85f, h * 0.83f)
                path.moveTo(w * 0.38f, h * 0.62f)
                path.lineTo(w * 0.54f, h * 0.88f)
            }
            // Monochrome minimal line glyphs for all remaining SF Symbol object keys
            "circle", "circle.dotted" -> {
                val r = min(w, h) * 0.36f
                drawCircle(color = color, radius = r, center = Offset(w / 2f, h / 2f), style = stroke)
                return
            }
            "circle.fill" -> {
                val r = min(w, h) * 0.34f
                drawCircle(color = color.copy(alpha = 0.85f), radius = r, center = Offset(w / 2f, h / 2f))
                return
            }
            "circle.hexagongrid" -> {
                val r = min(w, h) * 0.11f
                val offsets = listOf(
                    0f to -0.24f, -0.21f to -0.12f, 0.21f to -0.12f,
                    0f to 0f, -0.21f to 0.12f, 0.21f to 0.12f, 0f to 0.24f,
                )
                offsets.forEach { (ox, oy) ->
                    drawCircle(color = color, radius = r, center = Offset(w * (0.5f + ox), h * (0.5f + oy)), style = stroke)
                }
                return
            }
            "square", "rectangle.portrait", "doc", "ticket", "shippingbox" -> {
                val insetX = if (name == "rectangle.portrait" || name == "doc") w * 0.22f else w * 0.16f
                val insetY = if (name == "ticket") h * 0.26f else h * 0.16f
                path.addRoundRect(
                    androidx.compose.ui.geometry.RoundRect(
                        left = insetX, top = insetY, right = w - insetX, bottom = h - insetY,
                        cornerRadius = CornerRadius(w * 0.06f, w * 0.06f),
                    ),
                )
                if (name == "shippingbox") {
                    path.moveTo(insetX, h * 0.42f); path.lineTo(w - insetX, h * 0.42f)
                    path.moveTo(w * 0.5f, insetY); path.lineTo(w * 0.5f, h * 0.42f)
                } else if (name == "doc") {
                    path.moveTo(w * 0.34f, h * 0.42f); path.lineTo(w * 0.66f, h * 0.42f)
                    path.moveTo(w * 0.34f, h * 0.56f); path.lineTo(w * 0.58f, h * 0.56f)
                }
            }
            "square.grid.2x2" -> {
                val g = w * 0.16f
                val s = w * 0.30f
                val gap = w * 0.08f
                for (r in 0..1) for (c in 0..1) {
                    path.addRect(Rect(g + c * (s + gap), g + r * (s + gap), g + c * (s + gap) + s, g + r * (s + gap) + s))
                }
            }
            "square.grid.3x3" -> {
                for (i in 1..2) {
                    val p = 0.16f + i * 0.226f
                    path.moveTo(w * p, h * 0.16f); path.lineTo(w * p, h * 0.84f)
                    path.moveTo(w * 0.16f, h * p); path.lineTo(w * 0.84f, h * p)
                }
                path.addRect(Rect(w * 0.16f, h * 0.16f, w * 0.84f, h * 0.84f))
            }
            "square.on.square" -> {
                path.addRect(Rect(w * 0.16f, h * 0.16f, w * 0.64f, h * 0.64f))
                path.addRect(Rect(w * 0.36f, h * 0.36f, w * 0.84f, h * 0.84f))
            }
            "window.vertical.closed" -> {
                path.addRect(Rect(w * 0.20f, h * 0.12f, w * 0.80f, h * 0.88f))
                path.moveTo(w * 0.50f, h * 0.12f); path.lineTo(w * 0.50f, h * 0.88f)
                path.moveTo(w * 0.20f, h * 0.50f); path.lineTo(w * 0.80f, h * 0.50f)
            }
            "door.left.hand.closed" -> {
                path.addRect(Rect(w * 0.24f, h * 0.12f, w * 0.76f, h * 0.88f))
                drawCircle(color = color, radius = w * 0.03f, center = Offset(w * 0.64f, h * 0.52f))
            }
            "envelope" -> {
                path.addRect(Rect(w * 0.12f, h * 0.24f, w * 0.88f, h * 0.76f))
                path.moveTo(w * 0.12f, h * 0.24f)
                path.lineTo(w * 0.50f, h * 0.56f)
                path.lineTo(w * 0.88f, h * 0.24f)
            }
            "book.closed" -> {
                path.addRect(Rect(w * 0.22f, h * 0.14f, w * 0.78f, h * 0.86f))
                path.moveTo(w * 0.32f, h * 0.14f); path.lineTo(w * 0.32f, h * 0.86f)
            }
            "leaf" -> {
                path.moveTo(w * 0.20f, h * 0.80f)
                path.quadraticBezierTo(w * 0.20f, h * 0.22f, w * 0.80f, h * 0.20f)
                path.quadraticBezierTo(w * 0.78f, h * 0.80f, w * 0.20f, h * 0.80f)
                path.moveTo(w * 0.16f, h * 0.84f); path.lineTo(w * 0.64f, h * 0.36f)
            }
            "tree" -> {
                path.moveTo(w * 0.50f, h * 0.12f)
                path.lineTo(w * 0.22f, h * 0.66f)
                path.lineTo(w * 0.78f, h * 0.66f)
                path.close()
                path.moveTo(w * 0.50f, h * 0.66f); path.lineTo(w * 0.50f, h * 0.88f)
            }
            "chair" -> {
                path.moveTo(w * 0.30f, h * 0.16f); path.lineTo(w * 0.30f, h * 0.84f)
                path.moveTo(w * 0.30f, h * 0.54f); path.lineTo(w * 0.72f, h * 0.54f); path.lineTo(w * 0.72f, h * 0.84f)
            }
            "table.furniture" -> {
                path.moveTo(w * 0.14f, h * 0.40f); path.lineTo(w * 0.86f, h * 0.40f)
                path.moveTo(w * 0.24f, h * 0.40f); path.lineTo(w * 0.24f, h * 0.78f)
                path.moveTo(w * 0.76f, h * 0.40f); path.lineTo(w * 0.76f, h * 0.78f)
            }
            "cup.and.saucer" -> {
                path.moveTo(w * 0.24f, h * 0.36f)
                path.lineTo(w * 0.24f, h * 0.62f)
                path.quadraticBezierTo(w * 0.24f, h * 0.74f, w * 0.46f, h * 0.74f)
                path.quadraticBezierTo(w * 0.68f, h * 0.74f, w * 0.68f, h * 0.62f)
                path.lineTo(w * 0.68f, h * 0.36f)
                path.close()
                path.moveTo(w * 0.68f, h * 0.42f)
                path.quadraticBezierTo(w * 0.82f, h * 0.42f, w * 0.82f, h * 0.52f)
                path.quadraticBezierTo(w * 0.82f, h * 0.60f, w * 0.68f, h * 0.60f)
                path.moveTo(w * 0.16f, h * 0.82f); path.lineTo(w * 0.78f, h * 0.82f)
            }
            "clock" -> {
                val r = min(w, h) * 0.36f
                path.addOval(Rect(w / 2f - r, h / 2f - r, w / 2f + r, h / 2f + r))
                path.moveTo(w * 0.50f, h * 0.50f); path.lineTo(w * 0.50f, h * 0.28f)
                path.moveTo(w * 0.50f, h * 0.50f); path.lineTo(w * 0.66f, h * 0.58f)
            }
            "sun.max" -> {
                val r = min(w, h) * 0.20f
                path.addOval(Rect(w / 2f - r, h / 2f - r, w / 2f + r, h / 2f + r))
                for (i in 0 until 8) {
                    val a = i * PI / 4.0
                    path.moveTo(w / 2f + (cos(a) * r * 1.45f).toFloat(), h / 2f + (sin(a) * r * 1.45f).toFloat())
                    path.lineTo(w / 2f + (cos(a) * r * 2.0f).toFloat(), h / 2f + (sin(a) * r * 2.0f).toFloat())
                }
            }
            "cloud", "cloud.rain" -> {
                path.moveTo(w * 0.26f, h * 0.62f)
                path.quadraticBezierTo(w * 0.12f, h * 0.62f, w * 0.16f, h * 0.46f)
                path.quadraticBezierTo(w * 0.24f, h * 0.26f, w * 0.48f, h * 0.30f)
                path.quadraticBezierTo(w * 0.66f, h * 0.20f, w * 0.76f, h * 0.38f)
                path.quadraticBezierTo(w * 0.88f, h * 0.44f, w * 0.80f, h * 0.62f)
                path.close()
                if (name == "cloud.rain") {
                    listOf(0.32f, 0.50f, 0.68f).forEach { rx ->
                        path.moveTo(w * rx, h * 0.70f); path.lineTo(w * (rx - 0.04f), h * 0.84f)
                    }
                }
            }
            "drop" -> {
                path.moveTo(w * 0.50f, h * 0.14f)
                path.quadraticBezierTo(w * 0.82f, h * 0.54f, w * 0.72f, h * 0.74f)
                path.quadraticBezierTo(w * 0.50f, h * 0.92f, w * 0.28f, h * 0.74f)
                path.quadraticBezierTo(w * 0.18f, h * 0.54f, w * 0.50f, h * 0.14f)
                path.close()
            }
            "umbrella" -> {
                path.moveTo(w * 0.14f, h * 0.50f)
                path.quadraticBezierTo(w * 0.50f, h * 0.10f, w * 0.86f, h * 0.50f)
                path.close()
                path.moveTo(w * 0.50f, h * 0.50f); path.lineTo(w * 0.50f, h * 0.82f)
                path.quadraticBezierTo(w * 0.50f, h * 0.90f, w * 0.40f, h * 0.88f)
            }
            "house" -> {
                path.moveTo(w * 0.14f, h * 0.48f); path.lineTo(w * 0.50f, h * 0.16f); path.lineTo(w * 0.86f, h * 0.48f)
                path.moveTo(w * 0.24f, h * 0.40f); path.lineTo(w * 0.24f, h * 0.84f); path.lineTo(w * 0.76f, h * 0.84f); path.lineTo(w * 0.76f, h * 0.40f)
            }
            "bird" -> {
                path.moveTo(w * 0.14f, h * 0.42f)
                path.quadraticBezierTo(w * 0.36f, h * 0.24f, w * 0.50f, h * 0.52f)
                path.quadraticBezierTo(w * 0.64f, h * 0.24f, w * 0.86f, h * 0.42f)
            }
            "bell" -> {
                path.moveTo(w * 0.24f, h * 0.70f)
                path.quadraticBezierTo(w * 0.28f, h * 0.24f, w * 0.50f, h * 0.22f)
                path.quadraticBezierTo(w * 0.72f, h * 0.24f, w * 0.76f, h * 0.70f)
                path.close()
                path.moveTo(w * 0.44f, h * 0.78f); path.lineTo(w * 0.56f, h * 0.78f)
            }
            "key" -> {
                val r = min(w, h) * 0.15f
                path.addOval(Rect(w * 0.16f, h * 0.5f - r, w * 0.16f + 2 * r, h * 0.5f + r))
                path.moveTo(w * 0.16f + 2 * r, h * 0.5f); path.lineTo(w * 0.84f, h * 0.5f)
                path.moveTo(w * 0.72f, h * 0.5f); path.lineTo(w * 0.72f, h * 0.64f)
                path.moveTo(w * 0.84f, h * 0.5f); path.lineTo(w * 0.84f, h * 0.62f)
            }
            "lightbulb" -> {
                val r = min(w, h) * 0.24f
                path.addArc(Rect(w / 2f - r, h * 0.18f, w / 2f + r, h * 0.18f + 2 * r), 135f, 270f)
                path.moveTo(w * 0.40f, h * 0.66f); path.lineTo(w * 0.60f, h * 0.66f)
                path.moveTo(w * 0.42f, h * 0.76f); path.lineTo(w * 0.58f, h * 0.76f)
            }
            "flag" -> {
                path.moveTo(w * 0.28f, h * 0.14f); path.lineTo(w * 0.28f, h * 0.86f)
                path.moveTo(w * 0.28f, h * 0.18f)
                path.quadraticBezierTo(w * 0.52f, h * 0.10f, w * 0.76f, h * 0.24f)
                path.lineTo(w * 0.76f, h * 0.50f)
                path.quadraticBezierTo(w * 0.52f, h * 0.36f, w * 0.28f, h * 0.44f)
            }
            "pencil" -> {
                path.moveTo(w * 0.22f, h * 0.78f)
                path.lineTo(w * 0.28f, h * 0.60f)
                path.lineTo(w * 0.72f, h * 0.16f)
                path.lineTo(w * 0.84f, h * 0.28f)
                path.lineTo(w * 0.40f, h * 0.72f)
                path.close()
            }
            "line.3.horizontal" -> {
                listOf(0.32f, 0.50f, 0.68f).forEach { y ->
                    path.moveTo(w * 0.18f, h * y); path.lineTo(w * 0.82f, h * y)
                }
            }
            "line.diagonal" -> {
                path.moveTo(w * 0.20f, h * 0.80f); path.lineTo(w * 0.80f, h * 0.20f)
            }
            "water.waves" -> {
                listOf(0.36f, 0.52f, 0.68f).forEach { y ->
                    path.moveTo(w * 0.16f, h * y)
                    path.quadraticBezierTo(w * 0.34f, h * (y - 0.08f), w * 0.50f, h * y)
                    path.quadraticBezierTo(w * 0.66f, h * (y + 0.08f), w * 0.84f, h * y)
                }
            }
            "road.lanes" -> {
                path.moveTo(w * 0.34f, h * 0.16f); path.lineTo(w * 0.16f, h * 0.84f)
                path.moveTo(w * 0.66f, h * 0.16f); path.lineTo(w * 0.84f, h * 0.84f)
                path.moveTo(w * 0.50f, h * 0.24f); path.lineTo(w * 0.50f, h * 0.38f)
                path.moveTo(w * 0.50f, h * 0.52f); path.lineTo(w * 0.50f, h * 0.74f)
            }
            "basket", "camera.macro", "hand.raised", "map", "mirror.side.left", "shoe", "tram" -> {
                when (name) {
                    "basket" -> {
                        path.moveTo(w * 0.20f, h * 0.44f); path.lineTo(w * 0.80f, h * 0.44f)
                        path.lineTo(w * 0.72f, h * 0.82f); path.lineTo(w * 0.28f, h * 0.82f); path.close()
                        path.moveTo(w * 0.34f, h * 0.44f); path.lineTo(w * 0.46f, h * 0.20f)
                        path.moveTo(w * 0.66f, h * 0.44f); path.lineTo(w * 0.54f, h * 0.20f)
                    }
                    "camera.macro" -> {
                        val r = min(w, h) * 0.26f
                        path.addOval(Rect(w / 2f - r, h / 2f - r, w / 2f + r, h / 2f + r))
                        path.addOval(Rect(w / 2f - r * 0.45f, h / 2f - r * 0.45f, w / 2f + r * 0.45f, h / 2f + r * 0.45f))
                    }
                    "map" -> {
                        path.moveTo(w * 0.16f, h * 0.22f); path.lineTo(w * 0.38f, h * 0.30f); path.lineTo(w * 0.62f, h * 0.20f); path.lineTo(w * 0.84f, h * 0.28f)
                        path.lineTo(w * 0.84f, h * 0.78f); path.lineTo(w * 0.62f, h * 0.70f); path.lineTo(w * 0.38f, h * 0.80f); path.lineTo(w * 0.16f, h * 0.72f); path.close()
                    }
                    "mirror.side.left" -> {
                        path.addOval(Rect(w * 0.28f, h * 0.14f, w * 0.72f, h * 0.74f))
                        path.moveTo(w * 0.50f, h * 0.74f); path.lineTo(w * 0.50f, h * 0.88f)
                    }
                    "tram" -> {
                        path.addRoundRect(androidx.compose.ui.geometry.RoundRect(w * 0.26f, h * 0.20f, w * 0.74f, h * 0.78f, CornerRadius(w * 0.08f, w * 0.08f)))
                        path.moveTo(w * 0.26f, h * 0.52f); path.lineTo(w * 0.74f, h * 0.52f)
                        path.moveTo(w * 0.50f, h * 0.12f); path.lineTo(w * 0.50f, h * 0.20f)
                    }
                    "shoe" -> {
                        path.moveTo(w * 0.20f, h * 0.42f); path.lineTo(w * 0.20f, h * 0.72f)
                        path.lineTo(w * 0.84f, h * 0.72f); path.quadraticBezierTo(w * 0.82f, h * 0.54f, w * 0.50f, h * 0.50f)
                        path.lineTo(w * 0.38f, h * 0.38f); path.close()
                    }
                    else -> { // hand.raised
                        path.moveTo(w * 0.32f, h * 0.82f); path.lineTo(w * 0.32f, h * 0.36f)
                        path.moveTo(w * 0.44f, h * 0.82f); path.lineTo(w * 0.44f, h * 0.20f)
                        path.moveTo(w * 0.56f, h * 0.82f); path.lineTo(w * 0.56f, h * 0.22f)
                        path.moveTo(w * 0.68f, h * 0.82f); path.lineTo(w * 0.68f, h * 0.38f)
                    }
                }
            }
            else -> {
                path.addRect(Rect(w * 0.20f, h * 0.20f, w * 0.80f, h * 0.80f))
            }
        }
        drawPath(path = path, color = color, style = stroke)
    }
}
