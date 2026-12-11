package app.luminous.features.home

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.luminous.designsystem.LuminousRadius
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography
import app.luminous.models.PhotoPrompt
import app.luminous.models.ThemeType
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

@Composable
fun InspirationThemeFullView(
    theme: PhotoPrompt,
    modifier: Modifier = Modifier,
) {
    val colors = LuminousTheme.colors
    val type = ThemeType.fromRaw(theme.type)
    val isSpecial = theme.isSpecial == true
    val eyebrow = if (isSpecial) {
        "SPECIAL INSPIRATION / 特别灵光"
    } else {
        "${type.englishName} / ${type.chineseName}"
    }

    Column(
        modifier = modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
    ) {
        Text(
            text = eyebrow,
            style = LuminousTypography.eyebrow,
            color = if (isSpecial) colors.filmBrown else colors.muted,
        )

        if (isSpecial) {
            Box(
                modifier = Modifier
                    .padding(vertical = LuminousSpacing.small)
                    .width(36.dp)
                    .height(1.dp)
                    .background(colors.filmBrown),
            )
        }

        if (type != ThemeType.POETRY && type != ThemeType.NARRATIVE) {
            ThemeArtworkBlock(
                theme = theme,
                type = type,
                modifier = Modifier
                    .fillMaxWidth()
                    .aspectRatio(4f / 3f)
                    .padding(vertical = LuminousSpacing.small)
                    .clip(RoundedCornerShape(LuminousRadius.medium)),
            )
        }

        if (type == ThemeType.COLOR || type == ThemeType.COLOR_PAIR) {
            val hexes = theme.visual?.colors.orEmpty()
            val names = theme.visual?.colorNames.orEmpty()
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
            ) {
                hexes.forEachIndexed { idx, hex ->
                    Row(
                        modifier = Modifier.weight(1f),
                        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.unit),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            text = names.getOrElse(idx) { "色彩 ${idx + 1}" },
                            style = LuminousTypography.eyebrow,
                            color = colors.ink,
                        )
                        Text(
                            text = hex,
                            style = LuminousTypography.mono,
                            color = colors.muted,
                        )
                    }
                }
            }
        }

        Text(
            text = theme.title,
            style = if (isSpecial) LuminousTypography.promptSpecial else LuminousTypography.prompt,
            color = colors.ink,
        )

        Text(
            text = theme.hint,
            style = LuminousTypography.supporting,
            color = colors.muted,
        )
    }
}

@Composable
fun ThemeArtworkBlock(
    theme: PhotoPrompt,
    type: ThemeType,
    modifier: Modifier = Modifier,
) {
    val colors = LuminousTheme.colors
    val parsedColors = theme.visual?.colors.orEmpty().mapNotNull { parseHex(it) }

    Surface(
        modifier = modifier,
        color = colors.paper,
        border = BorderStroke(0.8.dp, colors.subtleDivider),
        shape = RoundedCornerShape(LuminousRadius.medium),
    ) {
        when (type) {
            ThemeType.COLOR -> {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(parsedColors.firstOrNull() ?: colors.moss),
                )
            }
            ThemeType.COLOR_PAIR -> {
                Row(modifier = Modifier.fillMaxSize()) {
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .background(parsedColors.firstOrNull() ?: colors.moss),
                    )
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .background(parsedColors.getOrNull(1) ?: colors.paper),
                    )
                }
            }
            ThemeType.CHARACTER, ThemeType.SYMBOL -> {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    Text(
                        text = theme.visual?.glyph ?: theme.title,
                        fontFamily = FontFamily.Serif,
                        fontWeight = FontWeight.Light,
                        fontSize = 84.sp,
                        color = colors.ink,
                    )
                }
            }
            ThemeType.GEOMETRY -> {
                GeometryCanvas(
                    key = theme.visual?.geometry ?: "circle",
                    strokeColor = colors.forest,
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(LuminousSpacing.extraLarge),
                )
            }
            ThemeType.LIGHT -> {
                val style = theme.visual?.style ?: "glimmer"
                val gradient = when (style) {
                    "backlight", "silhouette" -> Brush.radialGradient(
                        listOf(colors.filmBrown.copy(alpha = 0.45f), colors.forest.copy(alpha = 0.85f)),
                    )
                    "blueHour" -> Brush.verticalGradient(
                        listOf(Color(0xFF457B9D).copy(alpha = 0.55f), colors.paper),
                    )
                    else -> Brush.linearGradient(
                        listOf(colors.paper, colors.filmBrown.copy(alpha = 0.35f), colors.paper),
                    )
                }
                Box(modifier = Modifier.fillMaxSize().background(gradient))
            }
            ThemeType.EMOTION -> {
                val bg = parsedColors.firstOrNull() ?: colors.moss
                val accent = parsedColors.getOrNull(1) ?: colors.paper
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(Brush.verticalGradient(listOf(bg.copy(alpha = 0.7f), accent))),
                )
            }
            ThemeType.TEXTURE -> {
                val lineColor = colors.divider
                Canvas(modifier = Modifier.fillMaxSize().padding(LuminousSpacing.large)) {
                    val rows = 8
                    val step = size.height / rows
                    for (i in 1 until rows) {
                        drawLine(
                            color = lineColor,
                            start = Offset(0f, i * step),
                            end = Offset(size.width, i * step),
                            strokeWidth = 1.5f,
                        )
                    }
                }
            }
            ThemeType.CONTRAST -> {
                Row(modifier = Modifier.fillMaxSize()) {
                    Box(modifier = Modifier.weight(1f).fillMaxHeight().background(colors.forest))
                    Box(modifier = Modifier.weight(1f).fillMaxHeight().background(colors.paper))
                }
            }
            ThemeType.CONSTRAINT -> {
                val strokeColor = colors.forest
                val slashColor = Color(0xFFB85C38)
                Canvas(modifier = Modifier.fillMaxSize().padding(LuminousSpacing.extraLarge)) {
                    drawRect(
                        color = strokeColor,
                        style = Stroke(width = 3f),
                    )
                    drawLine(
                        color = slashColor,
                        start = Offset(size.width * 0.2f, size.height * 0.8f),
                        end = Offset(size.width * 0.8f, size.height * 0.2f),
                        strokeWidth = 4f,
                        cap = StrokeCap.Round,
                    )
                }
            }
            ThemeType.PERSPECTIVE, ThemeType.OBJECT -> {
                val strokeColor = colors.forest
                Canvas(modifier = Modifier.fillMaxSize().padding(LuminousSpacing.extraLarge)) {
                    val inset = size.minDimension * 0.15f
                    drawRoundRect(
                        color = strokeColor,
                        topLeft = Offset(inset, inset),
                        size = Size(size.width - inset * 2, size.height - inset * 2),
                        style = Stroke(width = 3f),
                    )
                    drawCircle(
                        color = strokeColor.copy(alpha = 0.55f),
                        radius = size.minDimension * 0.08f,
                        center = Offset(size.width * 0.5f, size.height * 0.5f),
                        style = Stroke(width = 2.5f),
                    )
                }
            }
            ThemeType.POETRY, ThemeType.NARRATIVE -> {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    Text(
                        text = if (type == ThemeType.NARRATIVE) "？" else theme.title.take(1),
                        fontFamily = FontFamily.Serif,
                        fontWeight = FontWeight.Light,
                        fontSize = 72.sp,
                        color = colors.ink,
                    )
                }
            }
        }
    }
}

@Composable
private fun GeometryCanvas(
    key: String,
    strokeColor: Color,
    modifier: Modifier = Modifier,
) {
    Canvas(modifier = modifier) {
        val stroke = Stroke(width = 3.5f, cap = StrokeCap.Round, join = StrokeJoin.Round)
        val cx = size.width / 2f
        val cy = size.height / 2f
        val r = size.minDimension * 0.42f

        when (key) {
            "triangle" -> {
                val p = Path().apply {
                    moveTo(cx, cy - r)
                    lineTo(cx + r * 0.9f, cy + r * 0.78f)
                    lineTo(cx - r * 0.9f, cy + r * 0.78f)
                    close()
                }
                drawPath(p, strokeColor, style = stroke)
            }
            "square", "frame", "border" -> {
                drawRect(
                    color = strokeColor,
                    topLeft = Offset(cx - r, cy - r),
                    size = Size(r * 2, r * 2),
                    style = stroke,
                )
            }
            "rectangle" -> {
                drawRect(
                    color = strokeColor,
                    topLeft = Offset(cx - r * 1.2f, cy - r * 0.75f),
                    size = Size(r * 2.4f, r * 1.5f),
                    style = stroke,
                )
            }
            "parallel", "horizontal" -> {
                drawLine(strokeColor, Offset(cx - r, cy - r * 0.4f), Offset(cx + r, cy - r * 0.4f), strokeWidth = 3.5f)
                drawLine(strokeColor, Offset(cx - r, cy + r * 0.4f), Offset(cx + r, cy + r * 0.4f), strokeWidth = 3.5f)
            }
            "cross" -> {
                drawLine(strokeColor, Offset(cx - r, cy), Offset(cx + r, cy), strokeWidth = 3.5f)
                drawLine(strokeColor, Offset(cx, cy - r), Offset(cx, cy + r), strokeWidth = 3.5f)
            }
            "diagonal" -> {
                drawLine(strokeColor, Offset(cx - r, cy + r), Offset(cx + r, cy - r), strokeWidth = 3.5f)
            }
            "rings", "repeat" -> {
                drawCircle(strokeColor, radius = r, center = Offset(cx, cy), style = stroke)
                drawCircle(strokeColor, radius = r * 0.55f, center = Offset(cx, cy), style = stroke)
            }
            "spiral" -> {
                val p = Path()
                for (step in 0..90) {
                    val theta = step * 0.18
                    val rad = (step / 90f) * r
                    val x = cx + (cos(theta) * rad).toFloat()
                    val y = cy + (sin(theta) * rad).toFloat()
                    if (step == 0) p.moveTo(x, y) else p.lineTo(x, y)
                }
                drawPath(p, strokeColor, style = stroke)
            }
            "wave", "curve" -> {
                val p = Path().apply {
                    moveTo(cx - r, cy)
                    cubicTo(cx - r * 0.4f, cy - r * 0.9f, cx + r * 0.4f, cy + r * 0.9f, cx + r, cy)
                }
                drawPath(p, strokeColor, style = stroke)
            }
            "grid", "thirds" -> {
                for (i in -1..1 step 2) {
                    val offset = r * 0.4f * i
                    drawLine(strokeColor, Offset(cx - r, cy + offset), Offset(cx + r, cy + offset), strokeWidth = 2.5f)
                    drawLine(strokeColor, Offset(cx + offset, cy - r), Offset(cx + offset, cy + r), strokeWidth = 2.5f)
                }
            }
            "arc", "openCircle" -> {
                drawArc(
                    color = strokeColor,
                    startAngle = -35f,
                    sweepAngle = 250f,
                    useCenter = false,
                    topLeft = Offset(cx - r, cy - r),
                    size = Size(r * 2, r * 2),
                    style = stroke,
                )
            }
            "radial" -> {
                for (i in 0 until 8) {
                    val angle = i * PI / 4.0
                    drawLine(
                        color = strokeColor,
                        start = Offset(cx, cy),
                        end = Offset(cx + (cos(angle) * r).toFloat(), cy + (sin(angle) * r).toFloat()),
                        strokeWidth = 2.5f,
                    )
                }
            }
            else -> {
                drawCircle(strokeColor, radius = r, center = Offset(cx, cy), style = stroke)
            }
        }
    }
}

private fun parseHex(hex: String): Color? =
    runCatching { Color(android.graphics.Color.parseColor(hex)) }.getOrNull()
