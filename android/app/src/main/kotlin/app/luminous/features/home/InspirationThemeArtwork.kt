package app.luminous.features.home

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.luminous.designsystem.LuminousIcons
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography
import app.luminous.features.home.InspirationVectorCatalog.drawDirectionArrow
import app.luminous.features.home.InspirationVectorCatalog.drawGeometry
import app.luminous.features.home.InspirationVectorCatalog.drawObjectGlyph
import app.luminous.features.home.InspirationVectorCatalog.drawViewfinder
import app.luminous.models.PhotoPrompt
import app.luminous.models.ThemeType

enum class ThemeRenderMode {
    FULL,
    COMPACT,
    DETAIL,
}

@Composable
fun InspirationThemeRenderer(
    theme: PhotoPrompt,
    mode: ThemeRenderMode,
    modifier: Modifier = Modifier,
) {
    val type = ThemeType.fromRaw(theme.type)
    val semanticsModifier = modifier.semantics(mergeDescendants = true) {
        contentDescription = "${type.chineseName}主题，${theme.title}。${theme.hint}"
    }
    when (mode) {
        ThemeRenderMode.FULL -> InspirationThemeFullContent(theme = theme, modifier = semanticsModifier)
        ThemeRenderMode.COMPACT -> InspirationThemeCompactContent(theme = theme, modifier = semanticsModifier)
        ThemeRenderMode.DETAIL -> InspirationThemeDetailContent(theme = theme, modifier = semanticsModifier)
    }
}

@Composable
fun InspirationThemeFullView(
    theme: PhotoPrompt,
    modifier: Modifier = Modifier,
) {
    InspirationThemeRenderer(theme = theme, mode = ThemeRenderMode.FULL, modifier = modifier)
}

@Composable
private fun InspirationThemeFullContent(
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
                mode = ThemeRenderMode.FULL,
                animated = true,
                modifier = Modifier
                    .fillMaxWidth()
                    .aspectRatio(4f / 3f)
                    .padding(vertical = LuminousSpacing.small),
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
            style = when {
                isSpecial -> LuminousTypography.promptSpecial
                type == ThemeType.POETRY || type == ThemeType.NARRATIVE -> LuminousTypography.prompt.copy(fontSize = 32.sp, lineHeight = 42.sp)
                else -> LuminousTypography.prompt
            },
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
private fun InspirationThemeCompactContent(
    theme: PhotoPrompt,
    modifier: Modifier = Modifier,
) {
    val colors = LuminousTheme.colors
    val type = ThemeType.fromRaw(theme.type)
    val isSpecial = theme.isSpecial == true
    val eyebrow = if (isSpecial) {
        "SPECIAL INSPIRATION / 特别灵光"
    } else if (type == ThemeType.WALK) {
        "WALK / 偶然的散步"
    } else {
        "${type.englishName} / ${type.chineseName}"
    }

    Row(
        modifier = modifier
            .fillMaxWidth()
            .padding(vertical = LuminousSpacing.compact),
        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        ThemeArtworkBlock(
            theme = theme,
            type = type,
            mode = ThemeRenderMode.COMPACT,
            cornerRadiusDp = 10f,
            modifier = if (type == ThemeType.WALK) Modifier.size(width = 84.dp, height = 63.dp) else Modifier.size(80.dp),
        )
        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Text(
                text = eyebrow,
                style = LuminousTypography.eyebrow,
                color = if (isSpecial) colors.filmBrown else colors.muted,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                text = theme.title,
                style = LuminousTypography.detailPrompt,
                color = colors.ink,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                text = theme.hint,
                style = LuminousTypography.caption,
                color = colors.muted,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        Icon(
            imageVector = LuminousIcons.ArrowUpRight,
            contentDescription = null,
            tint = colors.muted,
            modifier = Modifier.size(18.dp),
        )
    }
}

@Composable
private fun InspirationThemeDetailContent(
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

    Row(
        modifier = modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        ThemeArtworkBlock(
            theme = theme,
            type = type,
            mode = ThemeRenderMode.DETAIL,
            cornerRadiusDp = 8f,
            modifier = if (type == ThemeType.WALK) Modifier.size(width = 64.dp, height = 48.dp) else Modifier.size(64.dp),
        )
        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(3.dp),
        ) {
            Text(
                text = eyebrow,
                style = LuminousTypography.eyebrow,
                color = if (isSpecial) colors.filmBrown else colors.muted,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                text = theme.title,
                style = LuminousTypography.detailPrompt,
                color = colors.ink,
            )
            Text(
                text = theme.hint,
                style = LuminousTypography.caption,
                color = colors.muted,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
fun ThemeArtworkBlock(
    theme: PhotoPrompt,
    type: ThemeType,
    modifier: Modifier = Modifier,
    mode: ThemeRenderMode = ThemeRenderMode.FULL,
    animated: Boolean = false,
    cornerRadiusDp: Float = 14f,
) {
    val colors = LuminousTheme.colors
    val parsedColors = remember(theme.id) {
        theme.visual?.colors.orEmpty().mapNotNull { parseHex(it) }
    }
    val shape = RoundedCornerShape(cornerRadiusDp.dp)
    val needsBorder = type == ThemeType.COLOR || type == ThemeType.COLOR_PAIR
    val isTransparentWalk = type == ThemeType.WALK

    Surface(
        modifier = modifier,
        color = if (isTransparentWalk) Color.Transparent else colors.paper,
        border = when {
            isTransparentWalk -> null
            needsBorder -> BorderStroke(0.7.dp, colors.divider)
            else -> BorderStroke(0.5.dp, colors.subtleDivider)
        },
        shape = shape,
    ) {
        BoxWithConstraints(modifier = Modifier.fillMaxSize()) {
            val widthDp = maxWidth.value
            val isCompact = widthDp < 140f
            val strokeDp = if (isCompact) 1.35f else 1.8f
            val density = LocalDensity.current
            val strokePx = with(density) { strokeDp.dp.toPx() }

            when (type) {
                ThemeType.COLOR -> ColorThemeArtwork(
                    color = parsedColors.firstOrNull() ?: colors.moss,
                    hex = theme.visual?.colors?.firstOrNull(),
                    showInnerHex = widthDp >= 160f,
                    inkFallback = colors.ink,
                )
                ThemeType.COLOR_PAIR -> ColorPairThemeArtwork(
                    first = parsedColors.firstOrNull() ?: colors.moss,
                    second = parsedColors.getOrNull(1) ?: colors.paper,
                )
                ThemeType.CHARACTER, ThemeType.SYMBOL -> {
                    val glyphSize = (widthDp * 0.44f).coerceIn(36f, 108f).sp
                    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        Text(
                            text = theme.visual?.glyph ?: theme.title,
                            fontFamily = FontFamily.Serif,
                            fontWeight = FontWeight.Light,
                            fontSize = glyphSize,
                            color = colors.ink,
                            textAlign = TextAlign.Center,
                        )
                    }
                }
                ThemeType.GEOMETRY -> {
                    val key = theme.visual?.geometry ?: "circle"
                    val pad = (widthDp * 0.18f).dp
                    Canvas(modifier = Modifier.fillMaxSize().padding(pad)) {
                        drawGeometry(name = key, strokeColor = colors.forest, strokeWidthPx = strokePx)
                    }
                }
                ThemeType.LIGHT -> LightThemeArtwork(
                    style = theme.visual?.style ?: "glimmer",
                    filmSurface = colors.filmSurface,
                    isCompact = isCompact,
                )
                ThemeType.EMOTION -> EmotionThemeArtwork(
                    style = theme.visual?.style ?: "open",
                    paletteColors = parsedColors,
                    defaultColors = listOf(colors.moss, colors.paper),
                    forest = colors.forest,
                    isCompact = isCompact,
                )
                ThemeType.TEXTURE -> TextureThemeArtwork(
                    style = theme.visual?.style ?: "lines",
                    forest = colors.forest,
                )
                ThemeType.PERSPECTIVE -> {
                    val style = theme.visual?.style ?: "frame"
                    Canvas(modifier = Modifier.fillMaxSize()) {
                        drawViewfinder(color = colors.forest, strokeWidthPx = strokePx, scale = 0.44f)
                        if (style != "frame" && style != "distance") {
                            drawDirectionArrow(style = style, color = colors.muted, strokeWidthPx = strokePx)
                        } else if (style == "distance") {
                            drawCircle(
                                color = colors.muted,
                                radius = size.minDimension * 0.05f,
                                center = Offset(size.width * 0.5f, size.height * 0.5f),
                                style = Stroke(width = strokePx),
                            )
                        }
                    }
                }
                ThemeType.CONSTRAINT -> {
                    Canvas(modifier = Modifier.fillMaxSize()) {
                        drawViewfinder(color = colors.forest, strokeWidthPx = strokePx, scale = 0.48f)
                        rotate(degrees = -35f, pivot = Offset(size.width / 2f, size.height / 2f)) {
                            val barW = size.width * 0.52f
                            val barH = if (isCompact) 1.5.dp.toPx() else 2.dp.toPx()
                            drawLine(
                                color = Color(0xFFB85C38),
                                start = Offset(size.width / 2f - barW / 2f, size.height / 2f),
                                end = Offset(size.width / 2f + barW / 2f, size.height / 2f),
                                strokeWidth = barH,
                                cap = StrokeCap.Round,
                            )
                        }
                    }
                }
                ThemeType.CONTRAST -> {
                    val fontSize = if (isCompact) 15.sp else 26.sp
                    if (theme.title.contains("与")) {
                        val parts = theme.title.split("与", limit = 2)
                        val left = parts.firstOrNull().orEmpty()
                        val right = parts.getOrNull(1).orEmpty()
                        Row(
                            modifier = Modifier.fillMaxSize().padding(if (isCompact) 6.dp else 12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                text = left,
                                fontFamily = FontFamily.Serif,
                                fontSize = fontSize,
                                color = colors.ink,
                                textAlign = TextAlign.Center,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f),
                            )
                            Box(modifier = Modifier.width(1.dp).fillMaxHeight(0.65f).background(colors.divider))
                            Text(
                                text = right,
                                fontFamily = FontFamily.Serif,
                                fontSize = fontSize,
                                color = colors.ink,
                                textAlign = TextAlign.Center,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f),
                            )
                        }
                    } else {
                        Box(
                            modifier = Modifier.fillMaxSize().padding(if (isCompact) 6.dp else 12.dp),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                text = theme.title,
                                fontFamily = FontFamily.Serif,
                                fontSize = fontSize,
                                color = colors.ink,
                                textAlign = TextAlign.Center,
                            )
                        }
                    }
                }
                ThemeType.OBJECT -> {
                    val key = theme.visual?.`object` ?: "square.on.square"
                    val pad = (widthDp * 0.24f).dp
                    Canvas(modifier = Modifier.fillMaxSize().padding(pad)) {
                        drawObjectGlyph(name = key, color = colors.forest, strokeWidthPx = strokePx)
                    }
                }
                ThemeType.POETRY, ThemeType.NARRATIVE -> {
                    val glyphSize = (widthDp * 0.42f).coerceIn(28f, 88f).sp
                    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        Text(
                            text = if (type == ThemeType.NARRATIVE) "？" else theme.title.take(1),
                            fontFamily = FontFamily.Serif,
                            fontWeight = FontWeight.Light,
                            fontSize = glyphSize,
                            color = colors.ink,
                        )
                    }
                }
                ThemeType.WALK -> {
                    WalkingRouteArtwork(
                        visual = theme.visual,
                        mode = mode,
                        animated = animated,
                        modifier = Modifier.fillMaxSize(),
                    )
                }
            }
        }
    }
}

@Composable
private fun ColorThemeArtwork(
    color: Color,
    hex: String?,
    showInnerHex: Boolean,
    inkFallback: Color,
) {
    Box(modifier = Modifier.fillMaxSize().background(color), contentAlignment = Alignment.Center) {
        if (showInnerHex && hex != null) {
            Text(
                text = hex,
                style = LuminousTypography.mono,
                color = if (color.luminance() > 0.58f) inkFallback else Color.White,
            )
        }
    }
}

@Composable
private fun ColorPairThemeArtwork(
    first: Color,
    second: Color,
) {
    Row(modifier = Modifier.fillMaxSize()) {
        Box(modifier = Modifier.weight(1f).fillMaxHeight().background(first))
        Box(modifier = Modifier.weight(1f).fillMaxHeight().background(second))
    }
}

@Composable
private fun LightThemeArtwork(
    style: String,
    filmSurface: Color,
    isCompact: Boolean,
) {
    when (style) {
        "blueHour" -> {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(Brush.verticalGradient(listOf(Color(0xFF465D73), Color(0xFFA7B8C2)))),
            )
        }
        "reflection" -> {
            val scale = if (isCompact) 0.45f else 1f
            Column(
                modifier = Modifier.fillMaxSize().background(filmSurface),
                verticalArrangement = Arrangement.spacedBy((12f * scale).dp, Alignment.CenterVertically),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Box(modifier = Modifier.width((88f * scale).dp).height(2.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.80f)))
                Box(modifier = Modifier.width((125f * scale).dp).height(2.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.35f)))
                Box(modifier = Modifier.width((65f * scale).dp).height(2.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.15f)))
            }
        }
        "dappled" -> {
            Canvas(modifier = Modifier.fillMaxSize().background(filmSurface)) {
                val r1 = size.minDimension * 0.14f
                val r2 = size.minDimension * 0.20f
                drawCircle(
                    color = Color(0xFFD6C68F).copy(alpha = 0.70f),
                    radius = r1,
                    center = Offset(size.width * 0.35f, size.height * 0.36f),
                )
                drawCircle(
                    color = Color(0xFFD6C68F).copy(alpha = 0.35f),
                    radius = r2,
                    center = Offset(size.width * 0.68f, size.height * 0.66f),
                )
            }
        }
        else -> {
            Canvas(modifier = Modifier.fillMaxSize()) {
                val center = if (style == "backlight" || style == "silhouette") {
                    Offset(size.width * 0.5f, size.height * 0.5f)
                } else {
                    Offset(size.width * 0.85f, size.height * 0.15f)
                }
                drawRect(
                    brush = Brush.radialGradient(
                        colors = listOf(Color(0xFFEAD6A4), Color(0xFF586A61), filmSurface),
                        center = center,
                        radius = size.maxDimension * 0.85f,
                    ),
                )
                if (style == "backlight" || style == "silhouette") {
                    drawCircle(color = filmSurface, radius = size.minDimension * 0.22f, center = Offset(size.width * 0.5f, size.height * 0.5f))
                } else if (style == "glimmer") {
                    drawCircle(color = Color.White, radius = if (isCompact) 2.5.dp.toPx() else 4.5.dp.toPx(), center = Offset(size.width * 0.5f, size.height * 0.5f))
                }
            }
        }
    }
}

@Composable
private fun EmotionThemeArtwork(
    style: String,
    paletteColors: List<Color>,
    defaultColors: List<Color>,
    forest: Color,
    isCompact: Boolean,
) {
    val gradColors = if (paletteColors.size >= 2) paletteColors else defaultColors
    Canvas(modifier = Modifier.fillMaxSize()) {
        drawRect(
            brush = Brush.linearGradient(
                colors = gradColors,
                start = Offset.Zero,
                end = Offset(size.width, size.height),
            ),
        )
        val alpha = if (style == "alone") 0.75f else 0.25f
        val radius = size.minDimension * (if (style == "alone") 0.08f else 0.20f)
        val cx = size.width * (if (style == "alone") 0.68f else 0.38f)
        val cy = size.height * (if (style == "waiting") 0.66f else 0.50f)
        drawCircle(color = forest.copy(alpha = alpha), radius = radius, center = Offset(cx, cy))
    }
}

@Composable
private fun TextureThemeArtwork(
    style: String,
    forest: Color,
) {
    Canvas(
        modifier = Modifier
            .fillMaxSize()
            .background(Color(0xFFE8EDE4)),
    ) {
        val strokeColor = forest.copy(alpha = 0.24f)
        val stroke = Stroke(width = 1.dp.toPx(), cap = StrokeCap.Round)
        for (index in 0 until 18) {
            val x = index * size.width / 17f
            val y = ((index * 7) % 17) * size.height / 17f
            when (style) {
                "dots", "grain" -> {
                    val d = if (style == "grain") 2.dp.toPx() else 4.dp.toPx()
                    drawCircle(color = strokeColor, radius = d / 2f, center = Offset(x, y))
                }
                "waves" -> {
                    val p = Path().apply {
                        moveTo(x - 10.dp.toPx(), y)
                        quadraticBezierTo(x + 5.dp.toPx(), y - 12.dp.toPx(), x + 20.dp.toPx(), y)
                    }
                    drawPath(p, color = strokeColor, style = stroke)
                }
                "folds" -> {
                    val offset = ((index % 3) - 1) * 9.dp.toPx()
                    drawLine(
                        color = strokeColor,
                        start = Offset(x, 0f),
                        end = Offset(x + offset, size.height),
                        strokeWidth = 1.dp.toPx(),
                    )
                }
                else -> {
                    drawLine(
                        color = strokeColor,
                        start = Offset(x, 0f),
                        end = Offset(x, size.height),
                        strokeWidth = 1.dp.toPx(),
                    )
                }
            }
        }
    }
}

internal fun parseHex(hex: String): Color? {
    val clean = hex.trim().removePrefix("#")
    if (clean.length != 6) return null
    val rgb = clean.toLongOrNull(16) ?: return null
    return Color((0xFF000000L or rgb).toInt())
}
