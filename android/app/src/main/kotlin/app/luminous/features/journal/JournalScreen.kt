package app.luminous.features.journal

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousRadius
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography

private val WEEKDAY_HEADERS = listOf("日", "一", "二", "三", "四", "五", "六")

@Composable
fun JournalScreen(
    viewModel: JournalViewModel,
    onOpenSettings: () -> Unit,
    onOpenPhotoDetail: (String) -> Unit,
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val colors = LuminousTheme.colors
    val haptics = LocalHapticFeedback.current
    val exposureFlashAlpha = remember { Animatable(0f) }

    var showMonthPicker by remember { mutableStateOf(false) }
    var confirmReexposeDayKey by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(Unit) {
        viewModel.refresh()
    }

    LaunchedEffect(state.easterEggDayKey) {
        if (state.easterEggDayKey != null) {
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
                    style = LuminousTypography.section,
                    color = colors.ink,
                )
                IconButton(onClick = onOpenSettings) {
                    Icon(
                        imageVector = Icons.Outlined.Settings,
                        contentDescription = "设置",
                        tint = colors.ink,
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
                            imageVector = Icons.AutoMirrored.Rounded.KeyboardArrowLeft,
                            contentDescription = "上个月",
                            tint = colors.ink,
                        )
                    }
                    Text(
                        text = "${state.year} 年 ${state.month} 月",
                        style = LuminousTypography.control,
                        color = colors.ink,
                        modifier = Modifier
                            .clip(RoundedCornerShape(LuminousRadius.small))
                            .clickable { showMonthPicker = true }
                            .padding(horizontal = 8.dp, vertical = 4.dp),
                    )
                    IconButton(
                        onClick = { viewModel.shiftMonth(1) },
                        enabled = state.canAdvance,
                    ) {
                        Icon(
                            imageVector = Icons.AutoMirrored.Rounded.KeyboardArrowRight,
                            contentDescription = "下个月",
                            tint = if (state.canAdvance) colors.ink else colors.divider,
                        )
                    }
                }
                if (!state.isCurrentMonth) {
                    TextButton(onClick = { viewModel.returnToCurrentMonth() }) {
                        Text(text = "回到本月", style = LuminousTypography.eyebrow, color = colors.forest)
                    }
                }
            }

            LuminousDivider()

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
                horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
                verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
                modifier = Modifier.weight(1f),
            ) {
                items(state.cells) { cell ->
                    if (cell.dayNumber == null || cell.dayKey == null) {
                        Box(modifier = Modifier.aspectRatio(0.82f))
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
                style = LuminousTypography.supporting,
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
        YearMonthPickerDialog(
            initialYear = state.year,
            initialMonth = state.month,
            onDismiss = { showMonthPicker = false },
            onSelect = { year, month ->
                viewModel.selectYearMonth(year, month)
                showMonthPicker = false
            },
        )
    }

    state.easterEggDayKey?.let { targetDayKey ->
        AlertDialog(
            onDismissRequest = { viewModel.dismissEasterEgg() },
            containerColor = colors.paper,
            title = {
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(
                        text = "时间的例外",
                        style = LuminousTypography.section,
                        color = colors.ink,
                    )
                    Text(
                        text = "An exception to time.",
                        style = LuminousTypography.eyebrow,
                        color = colors.muted,
                    )
                }
            },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium)) {
                    Text(
                        text = "时间偶尔也会心软。\n你可以重新开始，也可以换一种方式记录世界。",
                        style = LuminousTypography.supporting,
                        color = colors.ink,
                    )
                    Button(
                        onClick = { confirmReexposeDayKey = targetDayKey },
                        colors = ButtonDefaults.buttonColors(
                            containerColor = colors.forest,
                            contentColor = colors.paper,
                        ),
                        shape = RoundedCornerShape(LuminousRadius.small),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Text("重新曝光", style = LuminousTypography.control)
                    }
                    OutlinedButton(
                        onClick = {
                            viewModel.dismissEasterEgg()
                            onOpenSettings()
                        },
                        border = BorderStroke(1.dp, colors.divider),
                        shape = RoundedCornerShape(LuminousRadius.small),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Text("重选主题", style = LuminousTypography.control, color = colors.ink)
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = { viewModel.dismissEasterEgg() }) {
                    Text("保留原样", style = LuminousTypography.control, color = colors.muted)
                }
            },
        )
    }

    confirmReexposeDayKey?.let { dayKey ->
        AlertDialog(
            onDismissRequest = { confirmReexposeDayKey = null },
            containerColor = colors.paper,
            title = {
                Text(
                    text = "确认重新曝光？",
                    style = LuminousTypography.section,
                    color = colors.ink,
                )
            },
            text = {
                Text(
                    text = "将删除 $dayKey 的照片及对应档案，并重置该日期的快门次数。此操作无法撤销。",
                    style = LuminousTypography.supporting,
                    color = colors.muted,
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    confirmReexposeDayKey = null
                    viewModel.reexposeDay(dayKey)
                }) {
                    Text("确认重置", style = LuminousTypography.control, color = colors.danger)
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmReexposeDayKey = null }) {
                    Text("取消", style = LuminousTypography.control, color = colors.muted)
                }
            },
        )
    }
}

@Composable
private fun YearMonthPickerDialog(
    initialYear: Int,
    initialMonth: Int,
    onDismiss: () -> Unit,
    onSelect: (Int, Int) -> Unit,
) {
    val colors = LuminousTheme.colors
    var pickerYear by remember { mutableIntStateOf(initialYear) }

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = colors.paper,
        title = {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                IconButton(onClick = { if (pickerYear > 1900) pickerYear -= 1 }) {
                    Icon(Icons.AutoMirrored.Rounded.KeyboardArrowLeft, contentDescription = "上一年", tint = colors.ink)
                }
                Text(text = "$pickerYear 年", style = LuminousTypography.section, color = colors.ink)
                IconButton(onClick = { pickerYear += 1 }) {
                    Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, contentDescription = "下一年", tint = colors.ink)
                }
            }
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small)) {
                for (row in 0 until 3) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
                    ) {
                        for (col in 1..4) {
                            val month = row * 4 + col
                            val selected = pickerYear == initialYear && month == initialMonth
                            Surface(
                                shape = RoundedCornerShape(LuminousRadius.small),
                                color = if (selected) colors.forest else colors.moss,
                                modifier = Modifier
                                    .weight(1f)
                                    .clickable { onSelect(pickerYear, month) },
                            ) {
                                Text(
                                    text = "${month}月",
                                    style = LuminousTypography.eyebrow,
                                    color = if (selected) colors.paper else colors.ink,
                                    textAlign = TextAlign.Center,
                                    modifier = Modifier.padding(vertical = 10.dp),
                                )
                            }
                        }
                    }
                }
                Spacer(modifier = Modifier.height(LuminousSpacing.unit))
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss) {
                Text("关闭", style = LuminousTypography.control, color = colors.muted)
            }
        },
    )
}

@Composable
private fun JournalDayTile(
    cell: JournalDayCell,
    onClick: () -> Unit,
) {
    val colors = LuminousTheme.colors
    val border = when (cell.status) {
        JournalDayStatus.REVEALED -> BorderStroke(1.dp, colors.forest)
        JournalDayStatus.PENDING_REVEAL -> BorderStroke(1.dp, colors.divider)
        else -> null
    }
    val bg = when (cell.status) {
        JournalDayStatus.REVEALED -> colors.moss
        JournalDayStatus.PENDING_REVEAL -> colors.paper
        else -> colors.paper
    }

    Surface(
        shape = RoundedCornerShape(LuminousRadius.small),
        color = bg,
        border = border,
        modifier = Modifier
            .aspectRatio(0.82f)
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClick = onClick,
            ),
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(LuminousSpacing.unit),
            verticalArrangement = Arrangement.SpaceBetween,
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(
                text = cell.dayNumber.toString(),
                style = LuminousTypography.eyebrow,
                color = if (cell.status == JournalDayStatus.EMPTY) colors.muted else colors.ink,
            )

            when (cell.status) {
                JournalDayStatus.REVEALED -> {
                    val thumb = cell.thumbnailBitmap
                    if (thumb != null) {
                        Image(
                            bitmap = thumb.asImageBitmap(),
                            contentDescription = cell.dayKey,
                            contentScale = ContentScale.Crop,
                            modifier = Modifier
                                .fillMaxWidth()
                                .weight(1f)
                                .clip(RoundedCornerShape(4.dp)),
                        )
                    } else {
                        Box(
                            modifier = Modifier
                                .size(8.dp)
                                .clip(CircleShape)
                                .background(colors.forest),
                        )
                    }
                }
                JournalDayStatus.PENDING_REVEAL -> {
                    Box(
                        modifier = Modifier
                            .size(8.dp)
                            .clip(CircleShape)
                            .background(colors.filmBrown),
                    )
                }
                JournalDayStatus.CONSUMED_NO_PHOTO -> {
                    Box(
                        modifier = Modifier
                            .size(5.dp)
                            .clip(CircleShape)
                            .background(colors.divider),
                    )
                }
                JournalDayStatus.EMPTY -> Unit
            }
        }
    }
}
