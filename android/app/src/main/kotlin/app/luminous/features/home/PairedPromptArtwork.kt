package app.luminous.features.home

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import app.luminous.core.together.CaptureSchedule
import app.luminous.core.together.TogetherCaptureMode
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.luminous.core.acrosstime.CaptureFormat
import app.luminous.core.acrosstime.PairedPrompt
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin

@Composable
fun PairedPromptArtwork(
    prompt: PairedPrompt,
    mode: ThemeRenderMode,
    modifier: Modifier = Modifier,
) {
    val colors = LuminousTheme.colors
    val parsedColors = remember(prompt.id) {
        prompt.colors.orEmpty().mapNotNull { hex ->
            runCatching { Color(android.graphics.Color.parseColor(hex)) }.getOrNull()
        }
    }

    Box(modifier = modifier.aspectRatio(4f / 3f)) {
        if (prompt.captureFormat == CaptureFormat.HALF_FRAME) {
            Row(
                modifier = Modifier.fillMaxSize(),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                repeat(2) { side ->
                    val customFill = if ((prompt.visualType == "color" || prompt.visualType == "temperature") && parsedColors.size > side) {
                        parsedColors[side]
                    } else null

                    Surface(
                        color = customFill ?: colors.surface,
                        border = BorderStroke(0.7.dp, colors.divider),
                        shape = RoundedCornerShape(if (mode == ThemeRenderMode.FULL) 8.dp else 4.dp),
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxSize(),
                    ) {
                        if (customFill == null) {
                            Canvas(modifier = Modifier.fillMaxSize()) {
                                val r = min(size.width, size.height)
                                val stroke = Stroke(width = 3.2f, cap = StrokeCap.Round, join = StrokeJoin.Round)
                                when (prompt.visualType) {
                                    "light" -> {
                                        if (side == 0) {
                                            drawCircle(colors.forest, radius = r * 0.21f, style = stroke)
                                        } else {
                                            drawCircle(colors.forest.copy(alpha = 0.82f), radius = r * 0.21f)
                                        }
                                    }
                                    "distance" -> {
                                        drawCircle(
                                            colors.forest.copy(alpha = if (side == 0) 0.55f else 0.9f),
                                            radius = r * (if (side == 0) 0.11f else 0.26f),
                                        )
                                    }
                                    "motion" -> {
                                        if (side == 0) {
                                            drawLine(colors.forest, Offset(size.width * 0.22f, size.height * 0.5f), Offset(size.width * 0.78f, size.height * 0.5f), strokeWidth = 3f, cap = StrokeCap.Round)
                                        } else {
                                            val p = Path().apply {
                                                moveTo(size.width * 0.2f, size.height * 0.5f)
                                                quadraticTo(size.width * 0.35f, size.height * 0.36f, size.width * 0.5f, size.height * 0.5f)
                                                quadraticTo(size.width * 0.65f, size.height * 0.64f, size.width * 0.8f, size.height * 0.5f)
                                            }
                                            drawPath(p, colors.forest, style = stroke)
                                        }
                                    }
                                    "walk" -> {
                                        val dash = if (side == 1) PathEffect.dashPathEffect(floatArrayOf(8f, 8f)) else null
                                        val start = if (side == 0) Offset(size.width * 0.22f, size.height * 0.58f) else Offset(size.width * 0.78f, size.height * 0.42f)
                                        val end = if (side == 0) Offset(size.width * 0.78f, size.height * 0.42f) else Offset(size.width * 0.22f, size.height * 0.58f)
                                        drawLine(colors.forest, start, end, strokeWidth = 3f, cap = StrokeCap.Round, pathEffect = dash)
                                    }
                                    "geometry" -> {
                                        if (side == 0) {
                                            drawCircle(colors.forest, radius = r * 0.22f, style = stroke)
                                        } else {
                                            val s = r * 0.42f
                                            drawRect(colors.forest, topLeft = Offset((size.width - s) / 2f, (size.height - s) / 2f), size = Size(s, s), style = stroke)
                                        }
                                    }
                                    else -> {
                                        drawCircle(
                                            colors.forest.copy(alpha = if (side == 0) 0.5f else 0.9f),
                                            radius = r * (if (side == 0) 0.16f else 0.22f),
                                            style = stroke,
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
        } else {
            val c1 = parsedColors.firstOrNull() ?: colors.forest
            val c2 = parsedColors.getOrNull(1) ?: colors.filmBrown
            Canvas(modifier = Modifier.fillMaxSize()) {
                val r = min(size.width, size.height)
                val cx = size.width / 2f
                val cy = size.height / 2f
                val stroke = Stroke(width = 3.2f, cap = StrokeCap.Round, join = StrokeJoin.Round)
                when (prompt.visualType) {
                    "overlap" -> {
                        drawCircle(c1.copy(alpha = 0.26f), radius = r * 0.27f, center = Offset(cx - r * 0.14f, cy))
                        val p = Path().apply {
                            moveTo(size.width * 0.56f, size.height * 0.78f)
                            lineTo(size.width * 0.56f, size.height * 0.24f)
                            moveTo(size.width * 0.56f, size.height * 0.54f)
                            lineTo(size.width * 0.40f, size.height * 0.36f)
                            moveTo(size.width * 0.56f, size.height * 0.46f)
                            lineTo(size.width * 0.72f, size.height * 0.32f)
                        }
                        drawPath(p, c2.copy(alpha = 0.85f), style = stroke)
                    }
                    "cosmos" -> {
                        drawCircle(c1.copy(alpha = 0.18f), radius = r * 0.33f, center = Offset(cx, cy))
                        for (i in 0 until 5) {
                            val angle = i * 1.25 + (prompt.visualSeed % 7) * 0.2
                            drawCircle(
                                c2.copy(alpha = 0.85f),
                                radius = 4f,
                                center = Offset(cx + cos(angle).toFloat() * r * 0.24f, cy + sin(angle).toFloat() * r * 0.20f),
                            )
                        }
                    }
                    "city", "architecture" -> {
                        drawRect(c1.copy(alpha = 0.72f), topLeft = Offset(cx - r * 0.31f, cy - r * 0.28f), size = Size(r * 0.42f, r * 0.64f), style = stroke)
                        drawCircle(c2.copy(alpha = 0.62f), radius = r * 0.26f, center = Offset(cx + r * 0.14f, cy - r * 0.08f), style = Stroke(width = 3f, pathEffect = PathEffect.dashPathEffect(floatArrayOf(10f, 8f))))
                    }
                    else -> {
                        drawCircle(c1.copy(alpha = 0.24f), radius = r * 0.27f, center = Offset(cx - r * 0.14f, cy))
                        drawCircle(c2.copy(alpha = 0.82f), radius = r * 0.27f, center = Offset(cx + r * 0.14f, cy), style = stroke)
                    }
                }
            }
        }
    }
}

@Composable
fun CaptureFormatIcon(
    format: CaptureFormat,
    color: Color,
    size: Dp = 20.dp,
    modifier: Modifier = Modifier,
) {
    Canvas(modifier = modifier.size(size)) {
        val w = this.size.width
        val h = this.size.height
        val stroke = Stroke(width = 1.4f.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
        when (format) {
            CaptureFormat.SINGLE -> {
                drawRoundRect(
                    color = color,
                    topLeft = Offset(w * 0.18f, h * 0.14f),
                    size = Size(w * 0.64f, h * 0.72f),
                    cornerRadius = CornerRadius(4f, 4f),
                    style = stroke,
                )
            }
            CaptureFormat.HALF_FRAME -> {
                drawRoundRect(
                    color = color,
                    topLeft = Offset(w * 0.12f, h * 0.22f),
                    size = Size(w * 0.76f, h * 0.56f),
                    cornerRadius = CornerRadius(4f, 4f),
                    style = stroke,
                )
                drawLine(color, Offset(w * 0.5f, h * 0.22f), Offset(w * 0.5f, h * 0.78f), strokeWidth = stroke.width)
            }
            CaptureFormat.DOUBLE_EXPOSURE -> {
                val r = min(w, h) * 0.28f
                drawCircle(color = color, radius = r, center = Offset(w * 0.36f, h * 0.5f), style = stroke)
                drawCircle(color = color, radius = r, center = Offset(w * 0.64f, h * 0.5f), style = stroke)
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CaptureFormatSheet(
    selectedFormat: CaptureFormat,
    isFormatLocked: Boolean,
    hasUnfinishedWork: Boolean,
    onSelect: (CaptureFormat) -> Unit,
    onFinalizeUnfinished: (() -> Unit)? = null,
    isPaired: Boolean = false,
    isTogetherScope: Boolean = false,
    selectedTogetherMode: TogetherCaptureMode = TogetherCaptureMode.TWO_HALVES,
    selectedTogetherSchedule: CaptureSchedule = CaptureSchedule.SAME_DAY,
    onSelectTogetherScope: ((Boolean) -> Unit)? = null,
    onSelectTogetherMode: ((TogetherCaptureMode) -> Unit)? = null,
    onSelectTogetherSchedule: ((CaptureSchedule) -> Unit)? = null,
    onInvitePartner: (() -> Unit)? = null,
    onDismiss: () -> Unit,
) {
    val colors = LuminousTheme.colors
    var activeTogetherTab by remember(isTogetherScope) { mutableStateOf(isTogetherScope) }
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        containerColor = colors.paper,
        contentColor = colors.ink,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = LuminousSpacing.large)
                .padding(bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(text = "FORMAT", style = LuminousTypography.eyebrow, color = colors.muted)
                Spacer(modifier = Modifier.weight(1f))
                if (isPaired) {
                    Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                        Text(
                            text = "个人",
                            style = LuminousTypography.control.copy(
                                fontWeight = if (!activeTogetherTab) FontWeight.Medium else FontWeight.Normal,
                            ),
                            color = if (!activeTogetherTab) colors.ink else colors.muted,
                            modifier = Modifier.clickable {
                                activeTogetherTab = false
                                onSelectTogetherScope?.invoke(false)
                            },
                        )
                        Text(
                            text = "彼此",
                            style = LuminousTypography.control.copy(
                                fontWeight = if (activeTogetherTab) FontWeight.Medium else FontWeight.Normal,
                            ),
                            color = if (activeTogetherTab) colors.ink else colors.muted,
                            modifier = Modifier.clickable {
                                activeTogetherTab = true
                                onSelectTogetherScope?.invoke(true)
                            },
                        )
                    }
                }
            }

            if (isPaired && activeTogetherTab) {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Row(modifier = Modifier.fillMaxWidth()) {
                        TogetherCaptureMode.entries.forEach { mode ->
                            val isSelected = mode == selectedTogetherMode
                            Column(
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(6.dp),
                                modifier = Modifier
                                    .weight(1f)
                                    .clickable(enabled = !isFormatLocked) {
                                        onSelectTogetherMode?.invoke(mode)
                                        if (mode == TogetherCaptureMode.SAME_PROMPT) {
                                            onDismiss()
                                        }
                                    }
                                    .padding(vertical = 8.dp),
                            ) {
                                TogetherFormatLinearIcon(
                                    mode = mode,
                                    color = if (isSelected) colors.forest else colors.muted,
                                )
                                Text(
                                    text = mode.title,
                                    style = LuminousTypography.control.copy(
                                        fontWeight = if (isSelected) FontWeight.Medium else FontWeight.Normal,
                                    ),
                                    color = if (isSelected) colors.ink else colors.muted,
                                )
                                Text(
                                    text = mode.englishTitle,
                                    style = LuminousTypography.eyebrow.copy(fontSize = 9.sp),
                                    color = colors.tertiary,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Box(
                                    modifier = Modifier
                                        .width(24.dp)
                                        .height(1.5.dp)
                                        .background(if (isSelected) colors.forest else Color.Transparent),
                                )
                            }
                        }
                    }

                    if (selectedTogetherMode != TogetherCaptureMode.SAME_PROMPT) {
                        Row(
                            modifier = Modifier.fillMaxWidth().padding(top = 4.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(18.dp),
                        ) {
                            Text(text = "拍摄时间", style = LuminousTypography.supporting, color = colors.muted)
                            Spacer(modifier = Modifier.weight(1f))
                            CaptureSchedule.entries.forEach { sched ->
                                val active = sched == selectedTogetherSchedule
                                Column(
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    modifier = Modifier
                                        .clickable(enabled = !isFormatLocked) {
                                            onSelectTogetherSchedule?.invoke(sched)
                                            onDismiss()
                                        }
                                        .padding(horizontal = 4.dp, vertical = 4.dp),
                                ) {
                                    Text(
                                        text = sched.title,
                                        style = LuminousTypography.control.copy(
                                            fontWeight = if (active) FontWeight.Medium else FontWeight.Normal,
                                        ),
                                        color = if (active) colors.ink else colors.muted,
                                    )
                                    Spacer(Modifier.height(2.dp))
                                    Box(
                                        modifier = Modifier
                                            .width(20.dp)
                                            .height(1.dp)
                                            .background(if (active) colors.ink else Color.Transparent),
                                    )
                                }
                            }
                        }
                    }
                }
            } else {
            Row(modifier = Modifier.fillMaxWidth()) {
                CaptureFormat.entries.forEach { format ->
                    val isSelected = format == selectedFormat
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(6.dp),
                        modifier = Modifier
                            .weight(1f)
                            .clickable(enabled = !isFormatLocked) {
                                onSelect(format)
                                onDismiss()
                            }
                            .padding(vertical = 8.dp),
                    ) {
                        CaptureFormatIcon(
                            format = format,
                            color = if (isSelected) colors.forest else colors.muted.copy(alpha = if (isFormatLocked) 0.35f else 1f),
                            size = 22.dp,
                        )
                        Text(
                            text = format.chineseName,
                            style = LuminousTypography.control.copy(
                                fontWeight = if (isSelected) FontWeight.Medium else FontWeight.Normal,
                            ),
                            color = if (isSelected) colors.ink else colors.muted.copy(alpha = if (isFormatLocked) 0.35f else 1f),
                        )
                        Text(
                            text = format.englishName,
                            style = LuminousTypography.eyebrow.copy(fontSize = 9.sp),
                            color = colors.tertiary,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Box(
                            modifier = Modifier
                                .width(24.dp)
                                .height(1.5.dp)
                                .background(if (isSelected) colors.forest else Color.Transparent),
                        )
                    }
                }
            }
            }

            LuminousDivider(subtle = true)

            Text(
                text = selectedFormat.shortDescriptionZh,
                style = LuminousTypography.supporting,
                color = colors.muted,
            )

            if (isFormatLocked) {
                Text(
                    text = "今日快门或当前未完成作品已锁定拍摄方式。",
                    style = LuminousTypography.caption,
                    color = colors.tertiary,
                )
            }

            if (hasUnfinishedWork && onFinalizeUnfinished != null) {
                TextButton(onClick = {
                    onDismiss()
                    onFinalizeUnfinished()
                }) {
                    Text(text = "结束这组作品", color = colors.danger)
                }
            }

            if (!isPaired && onInvitePartner != null) {
                Text(
                    text = "＋ 邀请一个人",
                    style = LuminousTypography.control,
                    color = colors.muted,
                    modifier = Modifier
                        .clickable {
                            onDismiss()
                            onInvitePartner()
                        }
                        .padding(top = 2.dp),
                )
            }
        }
    }
}

@Composable
private fun TogetherFormatLinearIcon(mode: TogetherCaptureMode, color: Color) {
    Canvas(modifier = Modifier.size(width = 26.dp, height = 22.dp)) {
        val stroke = Stroke(width = 1.3.dp.toPx())
        val radius = CornerRadius(1.5.dp.toPx())
        when (mode) {
            TogetherCaptureMode.SAME_PROMPT -> {
                drawRoundRect(color = color, topLeft = Offset(5.dp.toPx(), 4.dp.toPx()), size = Size(16.dp.toPx(), 14.dp.toPx()), cornerRadius = radius, style = stroke)
            }
            TogetherCaptureMode.TWO_HALVES -> {
                val left = 2.dp.toPx()
                val top = 4.dp.toPx()
                val w = 22.dp.toPx()
                val h = 14.dp.toPx()
                drawRoundRect(color = color, topLeft = Offset(left, top), size = Size(w, h), cornerRadius = radius, style = stroke)
                drawLine(color = color, start = Offset(left + w / 2f, top), end = Offset(left + w / 2f, top + h), strokeWidth = stroke.width)
            }
            TogetherCaptureMode.DOUBLE_EXPOSURE -> {
                val r = 6.5.dp.toPx()
                val cy = size.height / 2f
                drawCircle(color = color, radius = r, center = Offset(size.width / 2f - 3.5.dp.toPx(), cy), style = stroke)
                drawCircle(color = color, radius = r, center = Offset(size.width / 2f + 3.5.dp.toPx(), cy), style = stroke)
            }
        }
    }
}
