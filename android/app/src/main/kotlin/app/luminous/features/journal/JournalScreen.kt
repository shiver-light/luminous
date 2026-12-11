package app.luminous.features.journal

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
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
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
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

    LaunchedEffect(Unit) {
        viewModel.refresh()
    }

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
                            if (cell.status == JournalDayStatus.REVEALED) {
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
            .clickable(enabled = cell.status == JournalDayStatus.REVEALED, onClick = onClick),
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
