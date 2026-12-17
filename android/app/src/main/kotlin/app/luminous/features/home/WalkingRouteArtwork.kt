package app.luminous.features.home

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import app.luminous.designsystem.LuminousAppearance
import app.luminous.designsystem.LuminousTheme
import app.luminous.models.ThemeVisual
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.min
import kotlin.math.sin

private data class WalkPalette(
    val primaryPath: Color,
    val secondaryPath: Color,
    val startPoint: Color,
    val endPoint: Color,
    val paperBg: Color,
)

@Composable
private fun rememberWalkPalette(): WalkPalette {
    val colors = LuminousTheme.colors
    val appearance = LuminousTheme.appearance
    val isDark = colors.paper.red < 0.3f
    return when (appearance) {
        LuminousAppearance.EDITORIAL -> if (isDark) {
            WalkPalette(Color(0xFFDED9CD), Color(0xFF787971), Color(0xFFDED9CD), Color(0xFFC58669), colors.paper)
        } else {
            WalkPalette(Color(0xFF34423A), Color(0xFFA4ACA4), Color(0xFF34423A), Color(0xFFA16E48), colors.paper)
        }
        LuminousAppearance.BOTANICAL -> WalkPalette(
            Color(0xFF40533C), Color(0xFF98A58A), Color(0xFF40533C), Color(0xFF99734D), colors.paper,
        )
        LuminousAppearance.DARKROOM -> WalkPalette(
            Color(0xFFDED9CD), Color(0xFF787971), Color(0xFFDED9CD), Color(0xFFC58669), colors.paper,
        )
    }
}

private sealed interface WalkCmd {
    data class Move(val x: Float, val y: Float) : WalkCmd
    data class Line(val x: Float, val y: Float) : WalkCmd
    data class Quad(val cx: Float, val cy: Float, val x: Float, val y: Float) : WalkCmd
    data class Cubic(val c1x: Float, val c1y: Float, val c2x: Float, val c2y: Float, val x: Float, val y: Float) : WalkCmd
}

private data class WalkSegment(
    val commands: List<WalkCmd>,
    val dashed: Boolean = false,
    val lineWidth: Float = 1.0f,
    val opacity: Float = 0.85f,
)

private data class WalkDot(
    val x: Float,
    val y: Float,
    val radius: Float = 1.6f,
    val opacity: Float = 0.85f,
)

private data class WalkSpec(
    val primaryPath: WalkSegment,
    val primaryLineWidth: Float = 1.55f,
    val primaryDashed: Boolean = false,
    val auxiliaryPaths: List<WalkSegment> = emptyList(),
    val dots: List<WalkDot> = emptyList(),
    val startPoint: Pair<Float, Float>? = null,
    val endPoint: Pair<Float, Float>? = null,
    val endRadius: Float = 4.2f,
    val isPauseEnd: Boolean = false,
)

/**
 * 统一「偶然的散步」矢量路线组件（ViewBox 120 x 90, 4:3），坐标与 iOS WalkingRouteArtwork 对齐。
 */
@Composable
fun WalkingRouteArtwork(
    visual: ThemeVisual?,
    mode: ThemeRenderMode,
    modifier: Modifier = Modifier,
    animated: Boolean = false,
) {
    val palette = rememberWalkPalette()
    val spec = remember(visual) { buildWalkSpec(visual) }
    val strokeScale = when (mode) {
        ThemeRenderMode.FULL -> 1.0f
        ThemeRenderMode.COMPACT -> 1.15f
        ThemeRenderMode.DETAIL -> 1.2f
    }

    val key = "${visual?.subtype}_${visual?.variant}_${visual?.visualSeed}"
    val startAlpha = remember(key) { Animatable(if (animated && mode == ThemeRenderMode.FULL) 0f else 1f) }
    val pathProgress = remember(key) { Animatable(if (animated && mode == ThemeRenderMode.FULL) 0f else 1f) }
    val endAlpha = remember(key) { Animatable(if (animated && mode == ThemeRenderMode.FULL) 0f else 1f) }

    LaunchedEffect(key, animated, mode) {
        if (animated && mode == ThemeRenderMode.FULL) {
            startAlpha.snapTo(0f)
            pathProgress.snapTo(0f)
            endAlpha.snapTo(0f)
            startAlpha.animateTo(1f, tween(120, easing = FastOutSlowInEasing))
            pathProgress.animateTo(1f, tween(560, easing = FastOutSlowInEasing))
            endAlpha.animateTo(1f, tween(150, easing = FastOutSlowInEasing))
        } else {
            startAlpha.snapTo(1f)
            pathProgress.snapTo(1f)
            endAlpha.snapTo(1f)
        }
    }

    Canvas(modifier = modifier.aspectRatio(4f / 3f)) {
        val w = size.width
        val h = size.height
        val scale = min(w / 120f, h / 90f)
        val ox = (w - 120f * scale) * 0.5f
        val oy = (h - 90f * scale) * 0.5f
        fun map(x: Float, y: Float): Offset = Offset(ox + x * scale, oy + y * scale)

        fun buildPath(cmds: List<WalkCmd>): Path {
            val p = Path()
            for (cmd in cmds) {
                when (cmd) {
                    is WalkCmd.Move -> {
                        val pt = map(cmd.x, cmd.y)
                        p.moveTo(pt.x, pt.y)
                    }
                    is WalkCmd.Line -> {
                        val pt = map(cmd.x, cmd.y)
                        p.lineTo(pt.x, pt.y)
                    }
                    is WalkCmd.Quad -> {
                        val c = map(cmd.cx, cmd.cy)
                        val pt = map(cmd.x, cmd.y)
                        p.quadraticTo(c.x, c.y, pt.x, pt.y)
                    }
                    is WalkCmd.Cubic -> {
                        val c1 = map(cmd.c1x, cmd.c1y)
                        val c2 = map(cmd.c2x, cmd.c2y)
                        val pt = map(cmd.x, cmd.y)
                        p.cubicTo(c1.x, c1.y, c2.x, c2.y, pt.x, pt.y)
                    }
                }
            }
            return p
        }

        // 1. Auxiliary paths
        if (pathProgress.value > 0.05f) {
            for (aux in spec.auxiliaryPaths) {
                val path = buildPath(aux.commands)
                val dash = if (aux.dashed) {
                    PathEffect.dashPathEffect(floatArrayOf(3.6f * scale * strokeScale, 3.2f * scale * strokeScale))
                } else null
                drawPath(
                    path = path,
                    color = palette.secondaryPath.copy(alpha = aux.opacity),
                    style = Stroke(
                        width = aux.lineWidth * scale * strokeScale,
                        cap = StrokeCap.Round,
                        join = StrokeJoin.Round,
                        pathEffect = dash,
                    ),
                )
            }
        }

        // 2. Primary path (with optional PathMeasure trim)
        val fullMainPath = buildPath(spec.primaryPath.commands)
        val mainToDraw = if (pathProgress.value >= 0.999f) {
            fullMainPath
        } else {
            val trimmed = Path()
            val pm = PathMeasure()
            pm.setPath(fullMainPath, false)
            pm.getSegment(0f, pm.length * pathProgress.value, trimmed, true)
            trimmed
        }
        val mainDash = if (spec.primaryDashed) {
            PathEffect.dashPathEffect(floatArrayOf(4.0f * scale * strokeScale, 3.4f * scale * strokeScale))
        } else null
        drawPath(
            path = mainToDraw,
            color = palette.primaryPath,
            style = Stroke(
                width = spec.primaryLineWidth * scale * strokeScale,
                cap = StrokeCap.Round,
                join = StrokeJoin.Round,
                pathEffect = mainDash,
            ),
        )

        // 3. Intermediate dots
        if (pathProgress.value > 0.55f) {
            for (dot in spec.dots) {
                drawCircle(
                    color = palette.primaryPath.copy(alpha = dot.opacity),
                    radius = dot.radius * scale * strokeScale,
                    center = map(dot.x, dot.y),
                )
            }
        }

        // 4. Start point (solid)
        spec.startPoint?.let { (sx, sy) ->
            drawCircle(
                color = palette.startPoint.copy(alpha = startAlpha.value),
                radius = 2.8f * scale * strokeScale,
                center = map(sx, sy),
            )
        }

        // 5. End point (hollow or pause double-ring)
        spec.endPoint?.let { (ex, ey) ->
            val center = map(ex, ey)
            val r = spec.endRadius * scale * strokeScale
            val ea = endAlpha.value
            if (spec.isPauseEnd) {
                drawCircle(color = palette.endPoint.copy(alpha = ea), radius = r * 0.65f, center = center)
                drawCircle(
                    color = palette.primaryPath.copy(alpha = 0.45f * ea),
                    radius = r * 1.25f,
                    center = center,
                    style = Stroke(width = 0.9f * scale * strokeScale),
                )
            } else {
                drawCircle(color = palette.paperBg.copy(alpha = ea), radius = r, center = center)
                drawCircle(
                    color = palette.endPoint.copy(alpha = ea),
                    radius = r,
                    center = center,
                    style = Stroke(width = 1.45f * scale * strokeScale),
                )
            }
        }
    }
}

private fun buildWalkSpec(visual: ThemeVisual?): WalkSpec {
    val subtype = visual?.subtype ?: "chance"
    val variant = visual?.variant ?: "organicDrift"
    val minutes = visual?.durationMinutes ?: 5
    val targetSymbol = visual?.targetSymbol
    val seed = visual?.visualSeed ?: 1

    return when (subtype) {
        "turn" -> buildTurn(variant)
        "distance" -> buildDistance(variant, visual?.distanceLevel ?: 2, targetSymbol)
        "duration" -> buildDuration(variant, minutes)
        "reverse" -> buildReverse(variant, targetSymbol)
        "explore" -> buildExplore(variant)
        "seek" -> buildSeek(targetSymbol ?: "light", seed)
        "follow" -> buildFollow(variant)
        "pause" -> buildPause(variant)
        "detour" -> buildDetour(variant)
        else -> buildChance(variant, seed)
    }
}

private fun roundedPolyline(pts: List<Pair<Float, Float>>, radius: Float = 5f): List<WalkCmd> {
    if (pts.size < 2) return emptyList()
    if (pts.size == 2) return listOf(WalkCmd.Move(pts[0].first, pts[0].second), WalkCmd.Line(pts[1].first, pts[1].second))
    val cmds = mutableListOf<WalkCmd>(WalkCmd.Move(pts[0].first, pts[0].second))
    for (i in 1 until pts.lastIndex) {
        val (px, py) = pts[i - 1]
        val (cx, cy) = pts[i]
        val (nx, ny) = pts[i + 1]
        val v1x = px - cx; val v1y = py - cy
        val v2x = nx - cx; val v2y = ny - cy
        val l1 = hypot(v1x, v1y).coerceAtLeast(0.01f)
        val l2 = hypot(v2x, v2y).coerceAtLeast(0.01f)
        val r = min(radius, min(l1 * 0.4f, l2 * 0.4f))
        cmds.add(WalkCmd.Line(cx + v1x / l1 * r, cy + v1y / l1 * r))
        cmds.add(WalkCmd.Quad(cx, cy, cx + v2x / l2 * r, cy + v2y / l2 * r))
    }
    cmds.add(WalkCmd.Line(pts.last().first, pts.last().second))
    return cmds
}

private fun arrowHead(tx: Float, ty: Float, angleRad: Float, length: Float = 5.2f): WalkSegment {
    val spread = (PI * 0.78).toFloat()
    val p1x = tx + cos(angleRad + spread) * length
    val p1y = ty + sin(angleRad + spread) * length
    val p2x = tx + cos(angleRad - spread) * length
    val p2y = ty + sin(angleRad - spread) * length
    return WalkSegment(
        commands = listOf(WalkCmd.Move(p1x, p1y), WalkCmd.Line(tx, ty), WalkCmd.Line(p2x, p2y)),
        lineWidth = 1.3f,
        opacity = 0.95f,
    )
}

private fun arcCommands(cx: Float, cy: Float, r: Float, startDeg: Float, endDeg: Float, steps: Int = 28): List<WalkCmd> {
    val cmds = mutableListOf<WalkCmd>()
    for (i in 0..steps) {
        val t = i.toFloat() / steps.toFloat()
        val rad = ((startDeg + (endDeg - startDeg) * t) * PI / 180.0).toFloat()
        val x = cx + cos(rad) * r
        val y = cy + sin(rad) * r
        cmds.add(if (i == 0) WalkCmd.Move(x, y) else WalkCmd.Line(x, y))
    }
    return cmds
}

private fun targetSymbolSegments(symbol: String?, cx: Float, cy: Float): List<WalkSegment> = when (symbol) {
    null -> emptyList()
    "water" -> listOf(
        WalkSegment(listOf(WalkCmd.Move(cx - 10, cy + 8), WalkCmd.Quad(cx, cy + 5, cx + 10, cy + 8)), lineWidth = 0.95f, opacity = 0.75f),
        WalkSegment(listOf(WalkCmd.Move(cx - 7, cy + 12), WalkCmd.Quad(cx, cy + 10, cx + 7, cy + 12)), lineWidth = 0.95f, opacity = 0.60f),
    )
    "tree" -> listOf(
        WalkSegment(listOf(
            WalkCmd.Move(cx, cy + 6), WalkCmd.Line(cx, cy - 8),
            WalkCmd.Move(cx, cy - 2), WalkCmd.Line(cx - 5, cy - 6),
            WalkCmd.Move(cx, cy - 4), WalkCmd.Line(cx + 5, cy - 7),
        ), lineWidth = 1.0f, opacity = 0.75f),
    )
    "door" -> listOf(
        WalkSegment(listOf(
            WalkCmd.Move(cx - 5, cy + 7), WalkCmd.Line(cx - 5, cy - 6),
            WalkCmd.Line(cx + 5, cy - 6), WalkCmd.Line(cx + 5, cy + 7),
        ), lineWidth = 1.0f, opacity = 0.75f),
    )
    "light" -> listOf(
        WalkSegment(listOf(
            WalkCmd.Move(cx, cy - 8), WalkCmd.Line(cx, cy - 12),
            WalkCmd.Move(cx + 6, cy - 6), WalkCmd.Line(cx + 9, cy - 9),
            WalkCmd.Move(cx - 6, cy - 6), WalkCmd.Line(cx - 9, cy - 9),
        ), lineWidth = 0.95f, opacity = 0.75f),
    )
    "bench" -> listOf(
        WalkSegment(listOf(
            WalkCmd.Move(cx - 7, cy + 7), WalkCmd.Line(cx + 7, cy + 7),
            WalkCmd.Move(cx - 7, cy + 10), WalkCmd.Line(cx + 7, cy + 10),
        ), lineWidth = 1.0f, opacity = 0.75f),
    )
    "flower" -> {
        val cmds = mutableListOf<WalkCmd>()
        for (k in 0 until 5) {
            val a = (k * 2.0 * PI / 5.0 - PI / 2.0).toFloat()
            cmds.add(WalkCmd.Move(cx + cos(a) * 5.5f, cy + sin(a) * 5.5f))
            cmds.add(WalkCmd.Line(cx + cos(a) * 9.0f, cy + sin(a) * 9.0f))
        }
        listOf(WalkSegment(cmds, lineWidth = 1.0f, opacity = 0.75f))
    }
    "window" -> listOf(
        WalkSegment(listOf(
            WalkCmd.Move(cx - 6, cy - 6), WalkCmd.Line(cx + 6, cy - 6),
            WalkCmd.Line(cx + 6, cy + 6), WalkCmd.Line(cx - 6, cy + 6), WalkCmd.Line(cx - 6, cy - 6),
            WalkCmd.Move(cx, cy - 6), WalkCmd.Line(cx, cy + 6),
            WalkCmd.Move(cx - 6, cy), WalkCmd.Line(cx + 6, cy),
        ), lineWidth = 0.9f, opacity = 0.70f),
    )
    "reflection" -> listOf(
        WalkSegment(listOf(
            WalkCmd.Move(cx - 8, cy + 7), WalkCmd.Line(cx + 8, cy + 7),
            WalkCmd.Move(cx - 5, cy + 11), WalkCmd.Line(cx + 5, cy + 11),
        ), dashed = true, lineWidth = 0.95f, opacity = 0.70f),
    )
    else -> listOf(
        WalkSegment(listOf(WalkCmd.Move(cx - 6, cy + 8), WalkCmd.Line(cx + 6, cy + 8)), lineWidth = 0.95f, opacity = 0.65f),
    )
}

private fun buildTurn(variant: String): WalkSpec {
    val aux = mutableListOf<WalkSegment>()
    val pts = when (variant) {
        "doubleLeft" -> listOf(78f to 74f, 78f to 24f, 34f to 24f, 34f to 60f)
        "singleRight", "forkRight", "forwardUntilTurn" -> {
            if (variant == "forkRight") {
                aux.add(WalkSegment(listOf(WalkCmd.Move(42f, 32f), WalkCmd.Line(42f, 18f)), dashed = true, lineWidth = 1.0f, opacity = 0.65f))
            }
            listOf(42f to 74f, 42f to 32f, 90f to 32f)
        }
        "leftRight" -> listOf(76f to 74f, 76f to 48f, 44f to 48f, 44f to 20f)
        "rightLeft" -> listOf(44f to 74f, 44f to 48f, 76f to 48f, 76f to 20f)
        "secondTurn" -> {
            aux.add(WalkSegment(listOf(WalkCmd.Move(44f, 52f), WalkCmd.Line(70f, 52f)), dashed = true, lineWidth = 1.0f, opacity = 0.60f))
            listOf(44f to 74f, 44f to 28f, 86f to 28f)
        }
        "zigzag" -> listOf(32f to 72f, 32f to 48f, 64f to 48f, 64f to 24f, 92f to 24f)
        else -> listOf(76f to 74f, 76f to 32f, 30f to 32f)
    }
    return WalkSpec(
        primaryPath = WalkSegment(roundedPolyline(pts, radius = 6f)),
        auxiliaryPaths = aux,
        startPoint = pts.first(),
        endPoint = pts.last(),
    )
}

private fun buildDistance(variant: String, distanceLevel: Int, targetSymbol: String?): WalkSpec {
    val (start, end) = when (distanceLevel) {
        1 -> (34f to 48f) to (86f to 44f)
        3 -> (18f to 52f) to (102f to 38f)
        else -> (24f to 50f) to (96f to 42f)
    }
    val aux = mutableListOf<WalkSegment>()
    val ticks = if (variant == "segmentedDistance") 4 else if (variant == "threeMarkers") 3 else 2
    for (i in 1..ticks) {
        val t = i.toFloat() / (ticks + 1).toFloat()
        val px = start.first + (end.first - start.first) * t
        val py = start.second + (end.second - start.second) * t
        aux.add(WalkSegment(listOf(WalkCmd.Move(px, py - 3.5f), WalkCmd.Line(px, py + 3.5f)), lineWidth = 0.9f, opacity = 0.65f))
    }
    if (variant == "streetEnd") {
        aux.add(WalkSegment(listOf(WalkCmd.Move(end.first, end.second - 12f), WalkCmd.Line(end.first, end.second + 12f)), lineWidth = 1.0f, opacity = 0.7f))
    }
    aux.addAll(targetSymbolSegments(targetSymbol, end.first - 4f, end.second - 12f))
    return WalkSpec(
        primaryPath = WalkSegment(listOf(WalkCmd.Move(start.first, start.second), WalkCmd.Line(end.first, end.second))),
        primaryDashed = true,
        auxiliaryPaths = aux,
        startPoint = start,
        endPoint = end,
    )
}

private fun buildDuration(variant: String, minutes: Int): WalkSpec {
    val cx = 48f; val cy = 45f; val r = 20f
    val sweep = (minutes.toFloat() / 15f * 270f).coerceIn(32f, 300f)
    val startDeg = -90f
    val endDeg = startDeg + sweep
    val endRad = (endDeg * PI / 180.0).toFloat()
    val ax = cx + cos(endRad) * r
    val ay = cy + sin(endRad) * r
    val tail = 96f to if (variant == "arcShort") 28f else 48f

    val cmds = arcCommands(cx, cy, r, startDeg, endDeg).toMutableList()
    cmds.add(WalkCmd.Quad((ax + tail.first) * 0.5f, ay - 6f, tail.first, tail.second))

    val dialBg = WalkSegment(arcCommands(cx, cy, r, 0f, 355f), dashed = true, lineWidth = 0.9f, opacity = 0.45f)
    val hand = WalkSegment(listOf(WalkCmd.Move(cx, cy), WalkCmd.Line(cx + cos(endRad) * r * 0.65f, cy + sin(endRad) * r * 0.65f)), lineWidth = 1.0f, opacity = 0.7f)

    return WalkSpec(
        primaryPath = WalkSegment(cmds),
        auxiliaryPaths = listOf(dialBg, hand),
        startPoint = cx to (cy - r),
        endPoint = tail,
    )
}

private fun buildReverse(variant: String, targetSymbol: String?): WalkSpec {
    val start = 28f to 62f
    val aux = mutableListOf<WalkSegment>()
    val (end, cmds) = when (variant) {
        "halfCircle", "curvedReturn" -> {
            val e = 34f to 30f
            aux.add(arrowHead(e.first, e.second, PI.toFloat()))
            e to listOf(WalkCmd.Move(start.first, start.second), WalkCmd.Cubic(98f, 74f, 98f, 18f, e.first, e.second))
        }
        "reverseArrow", "retracePath" -> {
            val e = 42f to 48f
            aux.add(arrowHead(e.first, e.second, (PI - 0.1).toFloat()))
            e to listOf(WalkCmd.Move(start.first, start.second), WalkCmd.Line(86f, 32f), WalkCmd.Quad(78f, 48f, e.first, e.second))
        }
        else -> {
            val e = 44f to 26f
            aux.add(arrowHead(e.first, e.second, PI.toFloat()))
            e to roundedPolyline(listOf(start, 86f to 62f, 86f to 26f, e), radius = 10f)
        }
    }
    aux.addAll(targetSymbolSegments(targetSymbol, 94f, 38f))
    return WalkSpec(primaryPath = WalkSegment(cmds), auxiliaryPaths = aux, startPoint = start, endPoint = end)
}

private fun buildExplore(variant: String): WalkSpec {
    val start = 24f to 68f
    val split = 54f to 46f
    val mainEnd = if (variant == "unknownPath") 92f to 22f else 96f to 32f
    val aux = mutableListOf(
        WalkSegment(listOf(WalkCmd.Move(split.first, split.second), WalkCmd.Quad(74f, 58f, 86f, 64f)), dashed = true, lineWidth = 1.0f, opacity = 0.7f),
    )
    if (variant == "threeWays" || variant == "wandering") {
        aux.add(WalkSegment(listOf(WalkCmd.Move(split.first, split.second), WalkCmd.Quad(48f, 28f, 56f, 18f)), dashed = true, lineWidth = 1.0f, opacity = 0.55f))
    }
    return WalkSpec(
        primaryPath = WalkSegment(listOf(WalkCmd.Move(start.first, start.second), WalkCmd.Line(split.first, split.second), WalkCmd.Quad(74f, 30f, mainEnd.first, mainEnd.second))),
        auxiliaryPaths = aux,
        startPoint = start,
        endPoint = mainEnd,
    )
}

private fun buildSeek(targetSymbol: String, seed: Int): WalkSpec {
    val start = 22f to 64f
    val end = 86f to 34f
    val c1x = 42f + (seed % 10)
    val c2y = 68f - (seed % 12)
    return WalkSpec(
        primaryPath = WalkSegment(listOf(WalkCmd.Move(start.first, start.second), WalkCmd.Cubic(c1x, 24f, 64f, c2y, end.first, end.second))),
        auxiliaryPaths = targetSymbolSegments(targetSymbol, end.first + 2f, end.second),
        startPoint = start,
        endPoint = end,
    )
}

private fun buildFollow(variant: String): WalkSpec {
    val start = 22f to 60f
    val end = if (variant == "openSky") 92f to 22f else 98f to 34f
    val cy = if (variant == "wind") 26f else 52f
    val aux = mutableListOf(
        arrowHead(52f, 47f, -0.25f, 4.5f),
        arrowHead(76f, 40f, -0.32f, 4.5f),
    )
    if (variant == "wind") {
        aux.add(WalkSegment(listOf(WalkCmd.Move(28f, 44f), WalkCmd.Quad(58f, 18f, 88f, 22f)), dashed = true, lineWidth = 0.9f, opacity = 0.55f))
    } else if (variant == "trees" || variant == "shadow") {
        listOf(44f, 62f, 80f).forEach { x ->
            aux.add(WalkSegment(listOf(WalkCmd.Move(x, 24f), WalkCmd.Line(x, 32f)), lineWidth = 0.95f, opacity = 0.6f))
        }
    }
    return WalkSpec(
        primaryPath = WalkSegment(listOf(WalkCmd.Move(start.first, start.second), WalkCmd.Quad(58f, cy, end.first, end.second))),
        auxiliaryPaths = aux,
        startPoint = start,
        endPoint = end,
    )
}

private fun buildPause(variant: String): WalkSpec {
    val start = 26f to 54f
    val end = if (variant == "skyPause") 78f to 34f else 84f to 48f
    val bar = WalkSegment(listOf(WalkCmd.Move(end.first - 10f, end.second + 12f), WalkCmd.Line(end.first + 10f, end.second + 12f)), lineWidth = 0.9f, opacity = 0.55f)
    return WalkSpec(
        primaryPath = WalkSegment(listOf(WalkCmd.Move(start.first, start.second), WalkCmd.Quad(54f, 52f, end.first, end.second))),
        primaryDashed = true,
        auxiliaryPaths = listOf(bar),
        startPoint = start,
        endPoint = end,
        endRadius = 4.6f,
        isPauseEnd = true,
    )
}

private fun buildDetour(variant: String): WalkSpec {
    if (variant == "blockLoop") {
        val pts = listOf(34f to 66f, 34f to 24f, 88f to 24f, 88f to 66f, 48f to 66f)
        return WalkSpec(primaryPath = WalkSegment(roundedPolyline(pts, radius = 7f)), startPoint = pts.first(), endPoint = pts.last())
    }
    val cx = 60f; val cy = 45f; val r = 24f
    val startRad = (145.0 * PI / 180.0).toFloat()
    val endRad = (470.0 * PI / 180.0).toFloat()
    return WalkSpec(
        primaryPath = WalkSegment(arcCommands(cx, cy, r, 145f, 470f)),
        startPoint = (cx + cos(startRad) * r) to (cy + sin(startRad) * r),
        endPoint = (cx + cos(endRad) * r) to (cy + sin(endRad) * r),
    )
}

private fun buildChance(variant: String, seed: Int): WalkSpec {
    val jitter = ((seed % 11) - 5).toFloat()
    val start = 22f to (62f + jitter * 0.5f)
    val end = 96f to (30f - jitter * 0.5f)
    val aux = if (variant == "branchedDrift") {
        listOf(WalkSegment(listOf(WalkCmd.Move(58f, 46f), WalkCmd.Quad(74f, 50f, 82f, 66f)), dashed = true, lineWidth = 1.0f, opacity = 0.65f))
    } else emptyList()
    val dots = listOf(
        WalkDot(44f, 42f + jitter * 0.3f, 1.6f, 0.75f),
        WalkDot(68f, 48f - jitter * 0.3f, 1.6f, 0.75f),
    )
    return WalkSpec(
        primaryPath = WalkSegment(listOf(WalkCmd.Move(start.first, start.second), WalkCmd.Cubic(44f, 24f + jitter, 72f, 68f - jitter, end.first, end.second))),
        primaryDashed = variant == "dottedDrift",
        auxiliaryPaths = aux,
        dots = dots,
        startPoint = start,
        endPoint = end,
    )
}
