package app.luminous.features.journal

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.EaseInOut
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.keyframes
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.sp
import app.luminous.designsystem.ChromaArchiveCard
import app.luminous.designsystem.LuminousDivider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.luminous.designsystem.LuminousArchiveColors
import app.luminous.designsystem.LuminousConfirmationDialog
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousIcons
import app.luminous.designsystem.LuminousShapes
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTextButton
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography

private val WEEKDAY_HEADERS = listOf("日", "一", "二", "三", "四", "五", "六")

@Composable
fun JournalScreen(
    viewModel: JournalViewModel,
    onOpenSettings: () -> Unit,
    onNavigateHome: () -> Unit,
    onOpenPhotoDetail: (String) -> Unit,
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val colors = LuminousTheme.colors
    val context = LocalContext.current
    val view = LocalView.current
    val reduceMotion = remember(context) { isSystemReduceMotionEnabled(context) }
    val soundPlayer = remember { TimeExceptionSoundPlayer(context) }
    val exposureFlashAlpha = remember { Animatable(0f) }

    var showMonthPicker by remember { mutableStateOf(false) }
    var confirmReexpose by remember { mutableStateOf(false) }

    DisposableEffect(Unit) {
        onDispose { soundPlayer.release() }
    }

    LaunchedEffect(Unit) {
        viewModel.refresh()
    }

    LaunchedEffect(state.showEasterEgg, reduceMotion) {
        if (state.showEasterEgg && !reduceMotion) {
            exposureFlashAlpha.snapTo(0.85f)
            exposureFlashAlpha.animateTo(0f, animationSpec = tween(durationMillis = 420))
        }
    }

    Box(modifier = Modifier.fillMaxSize()) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.medium)
                .padding(bottom = LuminousSpacing.floatingBarClearance),
            verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = "时光",
                    style = LuminousTypography.pageTitle,
                    color = colors.ink,
                )
                Row(verticalAlignment = Alignment.CenterVertically) {
                    IconButton(onClick = { viewModel.toggleChromaMode() }) {
                        Canvas(modifier = Modifier.size(20.dp)) {
                            if (state.isChromaMode) {
                                val stroke = Stroke(width = 1.3f.dp.toPx())
                                drawRoundRect(
                                    color = colors.ink,
                                    topLeft = Offset(size.width * 0.1f, size.height * 0.16f),
                                    size = Size(size.width * 0.8f, size.height * 0.68f),
                                    cornerRadius = CornerRadius(2.dp.toPx(), 2.dp.toPx()),
                                    style = stroke,
                                )
                                drawCircle(
                                    color = colors.ink,
                                    radius = size.minDimension * 0.14f,
                                    style = stroke,
                                )
                            } else {
                                val gap = 2.5.dp.toPx()
                                val sq = (size.minDimension - gap) / 2f
                                drawRect(colors.ink.copy(alpha = 1.0f), Offset(0f, 0f), Size(sq, sq))
                                drawRect(colors.ink.copy(alpha = 0.6f), Offset(sq + gap, 0f), Size(sq, sq))
                                drawRect(colors.ink.copy(alpha = 0.4f), Offset(0f, sq + gap), Size(sq, sq))
                                drawRect(colors.ink.copy(alpha = 0.85f), Offset(sq + gap, sq + gap), Size(sq, sq))
                            }
                        }
                    }
                    IconButton(onClick = onOpenSettings) {
                        Icon(
                            imageVector = LuminousIcons.Settings,
                            contentDescription = "设置",
                            tint = colors.ink,
                            modifier = Modifier.size(LuminousIcons.iconSize),
                        )
                    }
                }
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    IconButton(onClick = { viewModel.shiftMonth(-1) }) {
                        Icon(
                            imageVector = LuminousIcons.Prev,
                            contentDescription = "上个月",
                            tint = colors.ink,
                            modifier = Modifier.size(LuminousIcons.iconSize),
                        )
                    }
                    Text(
                        text = "${state.year} 年 ${state.month} 月",
                        style = LuminousTypography.section,
                        color = colors.ink,
                        modifier = Modifier
                            .clip(LuminousShapes.control)
                            .clickable { showMonthPicker = true }
                            .padding(horizontal = 8.dp, vertical = 4.dp),
                    )
                    IconButton(
                        onClick = { viewModel.shiftMonth(1) },
                        enabled = state.canAdvance,
                    ) {
                        Icon(
                            imageVector = LuminousIcons.Next,
                            contentDescription = "下个月",
                            tint = if (state.canAdvance) colors.ink else colors.divider,
                            modifier = Modifier.size(LuminousIcons.iconSize),
                        )
                    }
                }
                if (!state.isCurrentMonth) {
                    LuminousTextButton(
                        text = "回到本月",
                        onClick = { viewModel.returnToCurrentMonth() },
                    )
                }
            }

            if (state.isChromaMode) {
                Row(
                    horizontalArrangement = Arrangement.spacedBy(16.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = "月度",
                        style = LuminousTypography.eyebrow,
                        color = if (!state.isYearChromaMode) colors.ink else colors.muted,
                        modifier = Modifier
                            .clickable { viewModel.setYearChromaMode(false) }
                            .padding(vertical = 4.dp),
                    )
                    Text(
                        text = "年度",
                        style = LuminousTypography.eyebrow,
                        color = if (state.isYearChromaMode) colors.ink else colors.muted,
                        modifier = Modifier
                            .clickable { viewModel.setYearChromaMode(true) }
                            .padding(vertical = 4.dp),
                    )
                }
            }

            if (state.isChromaMode && state.isYearChromaMode) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f)
                        .verticalScroll(rememberScrollState()),
                ) {
                    YearlyChromaView(
                        year = state.year,
                        entries = state.yearChromaEntries,
                        yearlyChroma = state.yearlyChroma,
                        daysCount = state.yearlyColorDaysCount,
                        todayDayKey = state.todayDayKey,
                        onOpenDayKey = onOpenPhotoDetail,
                    )
                }
            } else {

            LuminousDivider(subtle = true)

            Row(modifier = Modifier.fillMaxWidth()) {
                WEEKDAY_HEADERS.forEach { label ->
                    Text(
                        text = label,
                        style = LuminousTypography.eyebrow,
                        color = colors.muted,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.weight(1f),
                    )
                }
            }

            LazyVerticalGrid(
                columns = GridCells.Fixed(7),
                horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.unit),
                verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
                modifier = Modifier.weight(1f),
            ) {
                items(state.cells) { cell ->
                    if (cell.dayNumber == null || cell.dayKey == null) {
                        Box(modifier = Modifier.aspectRatio(0.76f))
                    } else {
                        JournalDayTile(
                            cell = cell,
                            shakeFeedback = if (state.shakeTapDayKey == cell.dayKey) state.shakeTapFeedback else null,
                            shakeTrigger = if (state.shakeTapDayKey == cell.dayKey) state.shakeTriggerToken else 0,
                            isChromaMode = state.isChromaMode,
                            reduceMotion = reduceMotion,
                            onClick = {
                                val tapResult = viewModel.registerDayTap(cell.dayKey)
                                TimeExceptionFeedback.forTap(tapResult.tapCount)?.let { fb ->
                                    soundPlayer.play(fb.sound)
                                    TimeExceptionHaptics.play(view, fb.haptic)
                                }
                                if (!tapResult.triggered && cell.status == JournalDayStatus.REVEALED) {
                                    onOpenPhotoDetail(cell.dayKey)
                                }
                            },
                        )
                    }
                }
            }

            if (state.isChromaMode) {
                val monthlyChroma = state.monthlyChroma
                if (monthlyChroma != null && state.monthlyColorDaysCount > 0) {
                    val monthName = java.time.Month.of(state.month)
                        .getDisplayName(java.time.format.TextStyle.FULL, java.util.Locale.ENGLISH)
                        .uppercase()
                    LuminousDivider(subtle = true)
                    Text(
                        text = "THE COLOR OF $monthName",
                        style = LuminousTypography.eyebrow.copy(letterSpacing = 1.3.sp),
                        color = colors.muted,
                    )
                    ChromaArchiveCard(signature = monthlyChroma)
                    Text(
                        text = "${state.monthlyColorDaysCount} DAYS IN COLOR",
                        style = LuminousTypography.mono.copy(fontSize = 10.sp),
                        color = colors.muted,
                    )
                }
            } else {
                Text(
                    text = if (state.revealedCountInMonth == 0) {
                        "本月尚无已显影作品。"
                    } else {
                        "本月已收藏 ${state.revealedCountInMonth} 张作品。"
                    },
                    style = LuminousTypography.caption,
                    color = colors.muted,
                )
            }
            }
        }

        if (exposureFlashAlpha.value > 0.01f) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(Color(0xFFFFFCF5).copy(alpha = exposureFlashAlpha.value)),
            )
        }
    }

    if (showMonthPicker) {
        LuminousMonthPickerDialog(
            browsedYear = state.year,
            browsedMonth = state.month,
            currentYear = state.currentYear,
            currentMonth = state.currentMonth,
            onDismiss = { showMonthPicker = false },
            onSelect = { year, month ->
                viewModel.selectYearMonth(year, month)
                showMonthPicker = false
            },
            onJumpToday = {
                viewModel.returnToCurrentMonth()
                showMonthPicker = false
            },
        )
    }

    val presentation = state.exceptionPresentation
    if (state.showEasterEgg && presentation != null) {
        TimeExceptionInterludeDialog(
            presentation = presentation,
            onReexpose = { confirmReexpose = true },
            onReselectTheme = {
                viewModel.resetTodayTheme(onResetComplete = onNavigateHome)
            },
            onDismiss = { viewModel.dismissEasterEgg() },
        )
    }

    if (confirmReexpose) {
        LuminousConfirmationDialog(
            title = "确认重新曝光？",
            message = "将删除今天（${state.todayDayKey}）的照片及对应档案，并重置今日快门次数，历史日期不变。此操作无法撤销。",
            confirmText = "确认重置",
            isDestructive = true,
            onConfirm = {
                confirmReexpose = false
                viewModel.reexposeToday()
            },
            onDismiss = { confirmReexpose = false },
        )
    }

    state.easterEggErrorMessage?.let { errorMsg ->
        LuminousConfirmationDialog(
            title = "无法重置今日主题",
            message = errorMsg,
            confirmText = "知道了",
            dismissText = "关闭",
            onConfirm = { viewModel.clearEasterEggError() },
            onDismiss = { viewModel.clearEasterEggError() },
        )
    }
}

@Composable
private fun LuminousMonthPickerDialog(
    browsedYear: Int,
    browsedMonth: Int,
    currentYear: Int,
    currentMonth: Int,
    onDismiss: () -> Unit,
    onSelect: (Int, Int) -> Unit,
    onJumpToday: () -> Unit,
) {
    val colors = LuminousTheme.colors
    val metrics = LuminousTheme.metrics
    var pickerYear by remember(browsedYear, browsedMonth) { mutableIntStateOf(browsedYear) }

    AlertDialog(
        onDismissRequest = onDismiss,
        shape = androidx.compose.foundation.shape.RoundedCornerShape(metrics.cornerDialog),
        containerColor = colors.dialogBackground,
        title = {
            Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small)) {
                Text(
                    text = "TIME / 时光",
                    style = LuminousTypography.eyebrow,
                    color = colors.muted,
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    IconButton(
                        onClick = { if (pickerYear > 1900) pickerYear -= 1 },
                        enabled = pickerYear > 1900,
                    ) {
                        Icon(
                            imageVector = LuminousIcons.Prev,
                            contentDescription = "上一年",
                            tint = if (pickerYear > 1900) colors.ink else colors.divider,
                            modifier = Modifier.size(LuminousIcons.iconSize),
                        )
                    }
                    Text(
                        text = "$pickerYear 年",
                        style = LuminousTypography.section,
                        color = colors.ink,
                    )
                    IconButton(
                        onClick = { if (pickerYear < currentYear) pickerYear += 1 },
                        enabled = pickerYear < currentYear,
                    ) {
                        Icon(
                            imageVector = LuminousIcons.Next,
                            contentDescription = "下一年",
                            tint = if (pickerYear < currentYear) colors.ink else colors.divider,
                            modifier = Modifier.size(LuminousIcons.iconSize),
                        )
                    }
                }
            }
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small)) {
                for (row in 0 until 3) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.unit),
                    ) {
                        for (col in 1..4) {
                            val month = row * 4 + col
                            val isFuture = pickerYear > currentYear || (pickerYear == currentYear && month > currentMonth)
                            val isSelected = pickerYear == browsedYear && month == browsedMonth
                            val isThisMonth = pickerYear == currentYear && month == currentMonth

                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .heightIn(min = 44.dp)
                                    .clip(LuminousShapes.pill)
                                    .background(if (isSelected) colors.forest else Color.Transparent)
                                    .clickable(enabled = !isFuture) { onSelect(pickerYear, month) },
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    text = "${month}月",
                                    style = LuminousTypography.control,
                                    color = when {
                                        isSelected -> colors.onPrimary
                                        isFuture -> colors.disabled
                                        isThisMonth -> colors.forest
                                        else -> colors.ink
                                    },
                                    textAlign = TextAlign.Center,
                                )
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {
            LuminousTextButton(text = "关闭", color = colors.muted, onClick = onDismiss)
        },
        dismissButton = {
            LuminousTextButton(text = "今月", color = colors.forest, onClick = onJumpToday)
        },
    )
}

@Composable
private fun JournalDayTile(
    cell: JournalDayCell,
    shakeFeedback: TimeExceptionFeedback?,
    shakeTrigger: Int,
    isChromaMode: Boolean,
    reduceMotion: Boolean,
    onClick: () -> Unit,
) {
    val colors = LuminousTheme.colors
    val density = LocalDensity.current
    val shakePhase = remember { Animatable(0f) }

    LaunchedEffect(shakeTrigger, shakeFeedback, reduceMotion) {
        if (reduceMotion || shakeFeedback == null || shakeFeedback.durationMs <= 0 || shakeTrigger == 0) {
            shakePhase.snapTo(0f)
        } else {
            val d = shakeFeedback.durationMs
            shakePhase.snapTo(0f)
            shakePhase.animateTo(
                targetValue = 0f,
                animationSpec = keyframes {
                    durationMillis = d
                    0f at 0
                    -1f at (d / 6)
                    1f at (2 * d / 6)
                    -0.6f at (3 * d / 6)
                    0.3f at (4 * d / 6)
                    -0.1f at (5 * d / 6)
                    0f at d
                },
            )
        }
    }

    Box(
        modifier = Modifier
            .aspectRatio(0.76f)
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClick = onClick,
            ),
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .graphicsLayer {
                    if (!reduceMotion && shakeFeedback != null) {
                        rotationZ = shakeFeedback.rotationDegrees * shakePhase.value
                        translationX = with(density) { shakeFeedback.offsetDp.dp.toPx() } * shakePhase.value
                    }
                }
                .padding(horizontal = 2.dp, vertical = 2.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
        Box(
            modifier = Modifier
                .size(22.dp)
                .clip(CircleShape)
                .background(if (cell.isToday) colors.forest else Color.Transparent),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                text = cell.dayNumber.toString(),
                style = LuminousTypography.eyebrow,
                color = when {
                    cell.isToday -> colors.onPrimary
                    cell.isFuture -> colors.disabled
                    cell.status == JournalDayStatus.EMPTY -> colors.muted
                    else -> colors.ink
                },
            )
        }

        Box(
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f),
            contentAlignment = Alignment.Center,
        ) {
            when (cell.status) {
                JournalDayStatus.REVEALED -> {
                    val dissolveProgress by animateFloatAsState(
                        targetValue = if (isChromaMode) 1f else 0f,
                        animationSpec = tween(
                            durationMillis = if (reduceMotion) 0 else 350,
                            easing = EaseInOut,
                        ),
                        label = "chromaDissolve",
                    )
                    val thumb = cell.thumbnailBitmap
                    val chroma = cell.chroma
                    if (thumb != null || chroma != null) {
                        Box(modifier = Modifier.fillMaxSize()) {
                            if (thumb != null) {
                                Image(
                                    bitmap = thumb.asImageBitmap(),
                                    contentDescription = cell.dayKey,
                                    contentScale = ContentScale.Fit,
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .alpha(1f - dissolveProgress),
                                )
                            }
                            if (chroma != null) {
                                Box(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .alpha(dissolveProgress)
                                        .background(chroma.composeColor),
                                )
                            }
                            if (!isChromaMode && cell.isUnfinishedAcrossTime) {
                                Box(
                                    modifier = Modifier
                                        .align(Alignment.TopEnd)
                                        .padding(2.dp)
                                        .size(6.dp)
                                        .clip(CircleShape)
                                        .background(colors.filmBrown),
                                )
                            }
                        }
                    } else {
                        Box(
                            modifier = Modifier
                                .size(7.dp)
                                .clip(CircleShape)
                                .background(colors.forest),
                        )
                    }
                }
                JournalDayStatus.PENDING_REVEAL -> {
                    Box(
                        modifier = Modifier
                            .size(7.dp)
                            .clip(CircleShape)
                            .background(colors.filmBrown),
                    )
                }
                JournalDayStatus.CONSUMED_NO_PHOTO -> {
                    Box(
                        modifier = Modifier
                            .size(4.dp)
                            .clip(CircleShape)
                            .background(colors.divider),
                    )
                }
                JournalDayStatus.EMPTY -> Unit
            }
        }
    }
    }
}
