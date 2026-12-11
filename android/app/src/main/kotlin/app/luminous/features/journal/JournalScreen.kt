package app.luminous.features.journal

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalHapticFeedback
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
    val haptics = LocalHapticFeedback.current
    val exposureFlashAlpha = remember { Animatable(0f) }

    var showMonthPicker by remember { mutableStateOf(false) }
    var confirmReexpose by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        viewModel.refresh()
    }

    LaunchedEffect(state.showEasterEgg) {
        if (state.showEasterEgg) {
            haptics.performHapticFeedback(HapticFeedbackType.LongPress)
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
                IconButton(onClick = onOpenSettings) {
                    Icon(
                        imageVector = LuminousIcons.Settings,
                        contentDescription = "设置",
                        tint = colors.ink,
                        modifier = Modifier.size(LuminousIcons.iconSize),
                    )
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
                            onClick = {
                                val triggered = viewModel.registerDayTap(cell.dayKey)
                                if (!triggered && cell.status == JournalDayStatus.REVEALED) {
                                    onOpenPhotoDetail(cell.dayKey)
                                }
                            },
                        )
                    }
                }
            }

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

    if (state.showEasterEgg) {
        SecretLetterDialog(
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
private fun SecretLetterDialog(
    onReexpose: () -> Unit,
    onReselectTheme: () -> Unit,
    onDismiss: () -> Unit,
) {
    val colors = LuminousTheme.colors
    val metrics = LuminousTheme.metrics
    AlertDialog(
        onDismissRequest = onDismiss,
        shape = androidx.compose.foundation.shape.RoundedCornerShape(metrics.cornerDialog),
        containerColor = colors.dialogBackground,
        title = {
            Column(
                modifier = Modifier.fillMaxWidth(),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
            ) {
                Canvas(modifier = Modifier.size(20.dp)) {
                    val cx = size.width / 2f
                    val cy = size.height / 2f
                    val rLong = size.minDimension * 0.48f
                    val rShort = size.minDimension * 0.28f
                    val starColor = LuminousArchiveColors.champagneGold
                    drawLine(starColor, Offset(cx, cy - rLong), Offset(cx, cy + rLong), strokeWidth = 2f, cap = StrokeCap.Round)
                    drawLine(starColor, Offset(cx - rLong, cy), Offset(cx + rLong, cy), strokeWidth = 2f, cap = StrokeCap.Round)
                    drawLine(starColor, Offset(cx - rShort, cy - rShort), Offset(cx + rShort, cy + rShort), strokeWidth = 1.5f, cap = StrokeCap.Round)
                    drawLine(starColor, Offset(cx + rShort, cy - rShort), Offset(cx - rShort, cy + rShort), strokeWidth = 1.5f, cap = StrokeCap.Round)
                }
                Text(
                    text = "时间的例外",
                    style = LuminousTypography.section,
                    color = colors.ink,
                    textAlign = TextAlign.Center,
                )
                Text(
                    text = "An exception to time.",
                    style = LuminousTypography.eyebrow,
                    color = colors.muted,
                    textAlign = TextAlign.Center,
                )
            }
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small)) {
                Text(
                    text = "时间偶尔也会心软。\n你可以重新开始，也可以换一种方式记录世界。",
                    style = LuminousTypography.supporting,
                    color = colors.ink,
                    textAlign = TextAlign.Center,
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(bottom = LuminousSpacing.small),
                )
                LuminousDivider(subtle = true)
                SecretActionRow(
                    title = "重新曝光",
                    subtitle = "重置今日照片与快门次数",
                    onClick = onReexpose,
                )
                LuminousDivider(subtle = true)
                SecretActionRow(
                    title = "重选主题",
                    subtitle = "重新寻找今天的灵感",
                    onClick = onReselectTheme,
                )
            }
        },
        confirmButton = {
            LuminousTextButton(text = "保留原样", color = colors.muted, onClick = onDismiss)
        },
    )
}

@Composable
private fun SecretActionRow(
    title: String,
    subtitle: String,
    onClick: () -> Unit,
) {
    val colors = LuminousTheme.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .clickable(onClick = onClick)
            .padding(vertical = LuminousSpacing.small),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Text(text = title, style = LuminousTypography.control, color = colors.ink)
            Text(text = subtitle, style = LuminousTypography.caption, color = colors.muted)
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
private fun JournalDayTile(
    cell: JournalDayCell,
    onClick: () -> Unit,
) {
    val colors = LuminousTheme.colors
    Column(
        modifier = Modifier
            .aspectRatio(0.76f)
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClick = onClick,
            )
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
                    val thumb = cell.thumbnailBitmap
                    if (thumb != null) {
                        Image(
                            bitmap = thumb.asImageBitmap(),
                            contentDescription = cell.dayKey,
                            contentScale = ContentScale.Fit,
                            modifier = Modifier.fillMaxSize(),
                        )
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
