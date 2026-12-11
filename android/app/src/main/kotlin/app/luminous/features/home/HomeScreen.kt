package app.luminous.features.home

import android.graphics.Bitmap
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.luminous.core.shutter.ShutterState
import app.luminous.designsystem.LuminousButton
import app.luminous.designsystem.LuminousConfirmationDialog
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousEmptyState
import app.luminous.designsystem.LuminousIcons
import app.luminous.designsystem.LuminousRadius
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography
import app.luminous.models.DailyPromptRecord
import app.luminous.models.InspirationMode
import app.luminous.models.PhotoPrompt
import app.luminous.models.ThemeType

@Composable
fun HomeScreen(
    viewModel: HomeViewModel,
    onOpenCamera: () -> Unit,
    onOpenPhotoDetail: (String) -> Unit,
    onOpenSettings: () -> Unit,
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val colors = LuminousTheme.colors
    var candidateToConfirm by remember { mutableStateOf<PhotoPrompt?>(null) }

    LaunchedEffect(Unit) {
        viewModel.refresh()
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.medium)
            .padding(bottom = LuminousSpacing.floatingBarClearance),
    ) {
        // Editorial top header
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = "Luminous.",
                style = LuminousTypography.brand,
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

        Spacer(modifier = Modifier.height(LuminousSpacing.compact))

        // Magazine date & shutter status row
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (state.dayKey.isNotEmpty()) {
                Text(
                    text = state.dayKey.replace("-", "."),
                    style = LuminousTypography.eyebrow,
                    color = colors.muted,
                )
            }
            val shutterStatusText = when (state.shutter?.state) {
                null -> "TODAY'S SHUTTER · 可用"
                ShutterState.PENDING_REVEAL -> "DEVELOPING · 待显影"
                ShutterState.REVEALED -> "TODAY'S FRAME · 已收藏"
                ShutterState.FAILED_CONSUMED, ShutterState.DELETED -> "SHUTTER · 已消耗"
                else -> "PROCESSING"
            }
            Text(
                text = shutterStatusText,
                style = LuminousTypography.eyebrow,
                color = colors.muted,
            )
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        when {
            state.isLoading -> {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f),
                    contentAlignment = Alignment.Center,
                ) {
                    CircularProgressIndicator(color = colors.forest)
                }
            }
            state.shutter?.state == ShutterState.PENDING_REVEAL -> {
                PendingRevealStage(revealTimeLabel = state.revealTimeLabel)
            }
            state.shutter?.state == ShutterState.REVEALED -> {
                RevealedStage(
                    dailyPrompt = state.dailyPrompt,
                    revealedBitmap = state.revealedBitmap,
                    onOpenDetail = { onOpenPhotoDetail(state.dayKey) },
                )
            }
            state.shutter?.state == ShutterState.FAILED_CONSUMED ||
                state.shutter?.state == ShutterState.DELETED -> {
                LuminousEmptyState(
                    eyebrow = "TODAY'S SHUTTER / 今日快门",
                    title = if (state.shutter?.state == ShutterState.DELETED) "今日作品已删除" else "今日快门已使用",
                    subtitle = "每个自然日仅提供一次快门机会，删除或失败不会恢复今日资格。明天再见。",
                )
            }
            else -> {
                UnshotInspirationStage(
                    dailyPrompt = state.dailyPrompt,
                    onSelectCandidate = { candidateToConfirm = it },
                    onOpenCamera = onOpenCamera,
                )
            }
        }

        state.errorMessage?.let { msg ->
            Spacer(modifier = Modifier.height(LuminousSpacing.medium))
            Text(text = msg, style = LuminousTypography.supporting, color = colors.danger)
        }

        Spacer(modifier = Modifier.weight(1f, fill = true))
        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        LuminousDivider(subtle = true)
        Spacer(modifier = Modifier.height(LuminousSpacing.compact))
        Text(
            text = "ONE DAY. ONE FRAME.",
            style = LuminousTypography.eyebrow,
            color = colors.muted,
        )
    }

    candidateToConfirm?.let { candidate ->
        LuminousConfirmationDialog(
            title = "确认今日灵光",
            message = "选定「${candidate.title}」后，今日命题将固定且不可更换。",
            confirmText = "确定",
            dismissText = "再看看",
            onConfirm = {
                viewModel.confirmChoice(candidate.id)
                candidateToConfirm = null
            },
            onDismiss = { candidateToConfirm = null },
        )
    }
}

@Composable
private fun UnshotInspirationStage(
    dailyPrompt: DailyPromptRecord?,
    onSelectCandidate: (PhotoPrompt) -> Unit,
    onOpenCamera: () -> Unit,
) {
    val colors = LuminousTheme.colors
    if (dailyPrompt == null) return

    when {
        dailyPrompt.mode == InspirationMode.FREESTYLE -> {
            Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small)) {
                Text(
                    text = "FREESTYLE / 自由灵感",
                    style = LuminousTypography.eyebrow,
                    color = colors.muted,
                )
                Text(
                    text = "把今天交给自己的直觉",
                    style = LuminousTypography.prompt,
                    color = colors.ink,
                )
                Text(
                    text = "今日无预设命题，以一次克制的快门记录眼前的真实。",
                    style = LuminousTypography.supporting,
                    color = colors.muted,
                )
                Spacer(modifier = Modifier.height(LuminousSpacing.medium))
                LuminousButton(text = "前往拍摄", onClick = onOpenCamera)
            }
        }
        dailyPrompt.mode == InspirationMode.CHOICE && !dailyPrompt.isConfirmed -> {
            Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium)) {
                Text(
                    text = "CHOICE / 选择今日灵光",
                    style = LuminousTypography.eyebrow,
                    color = colors.muted,
                )
                Text(
                    text = "从三个命题中选定今日方向",
                    style = LuminousTypography.section,
                    color = colors.ink,
                )
                Spacer(modifier = Modifier.height(LuminousSpacing.small))
                dailyPrompt.candidates.forEachIndexed { index, candidate ->
                    val type = ThemeType.fromRaw(candidate.type)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { onSelectCandidate(candidate) }
                            .padding(vertical = LuminousSpacing.compact),
                        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        ThemeArtworkBlock(
                            theme = candidate,
                            type = type,
                            modifier = Modifier.size(64.dp),
                        )
                        Column(
                            modifier = Modifier.weight(1f),
                            verticalArrangement = Arrangement.spacedBy(2.dp),
                        ) {
                            Text(
                                text = "${type.englishName} / ${type.chineseName}",
                                style = LuminousTypography.eyebrow,
                                color = colors.muted,
                            )
                            Text(
                                text = candidate.title,
                                style = LuminousTypography.detailPrompt,
                                color = colors.ink,
                            )
                            Text(
                                text = candidate.hint,
                                style = LuminousTypography.caption,
                                color = colors.muted,
                                maxLines = 1,
                            )
                        }
                        Icon(
                            imageVector = LuminousIcons.ArrowUpRight,
                            contentDescription = null,
                            tint = colors.muted,
                            modifier = Modifier.size(18.dp),
                        )
                    }
                    if (index < dailyPrompt.candidates.lastIndex) {
                        LuminousDivider(subtle = true)
                    }
                }
            }
        }
        else -> {
            Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.large)) {
                InspirationThemeFullView(theme = dailyPrompt.prompt)
                LuminousButton(text = "前往拍摄", onClick = onOpenCamera)
            }
        }
    }
}

@Composable
private fun PendingRevealStage(revealTimeLabel: String?) {
    val colors = LuminousTheme.colors
    Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium)) {
        Text(
            text = "DEVELOPING / 正在显影",
            style = LuminousTypography.eyebrow,
            color = colors.muted,
        )
        Surface(
            shape = RoundedCornerShape(LuminousRadius.small),
            color = colors.paper,
            border = BorderStroke(0.8.dp, colors.divider),
            modifier = Modifier
                .fillMaxWidth()
                .aspectRatio(1536f / 1579f),
        ) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(LuminousSpacing.large),
                verticalArrangement = Arrangement.Center,
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(
                    text = "今天的光线正在显影",
                    style = LuminousTypography.section,
                    color = colors.ink,
                )
                Spacer(modifier = Modifier.height(LuminousSpacing.small))
                Text(
                    text = revealTimeLabel?.let { "预计今日 $it 揭晓" } ?: "请耐心等待显影完成",
                    style = LuminousTypography.supporting,
                    color = colors.muted,
                )
            }
        }
        Text(
            text = "显影完成前暂不展示照片内容。",
            style = LuminousTypography.caption,
            color = colors.muted,
        )
    }
}

@Composable
private fun RevealedStage(
    dailyPrompt: DailyPromptRecord?,
    revealedBitmap: Bitmap?,
    onOpenDetail: () -> Unit,
) {
    val colors = LuminousTheme.colors
    val title = if (dailyPrompt?.mode == InspirationMode.FREESTYLE) {
        "无题"
    } else {
        dailyPrompt?.prompt?.title ?: "今日作品"
    }
    Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium)) {
        Text(
            text = "TODAY'S FRAME / 今日作品",
            style = LuminousTypography.eyebrow,
            color = colors.muted,
        )
        if (revealedBitmap != null) {
            Image(
                bitmap = revealedBitmap.asImageBitmap(),
                contentDescription = title,
                contentScale = ContentScale.Fit,
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable(onClick = onOpenDetail),
            )
        }
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clickable(onClick = onOpenDetail),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = title,
                style = LuminousTypography.prompt,
                color = colors.ink,
                modifier = Modifier.weight(1f),
            )
            Icon(
                imageVector = LuminousIcons.ArrowUpRight,
                contentDescription = "查看详情",
                tint = colors.muted,
                modifier = Modifier.size(LuminousIcons.iconSize),
            )
        }
        Text(
            text = "今天的世界，已被收藏。",
            style = LuminousTypography.supporting,
            color = colors.muted,
        )
    }
}
