package app.luminous.features.home

import android.graphics.Bitmap
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import app.luminous.designsystem.LuminousDivider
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
        verticalArrangement = Arrangement.spacedBy(LuminousSpacing.large),
    ) {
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
                    imageVector = Icons.Outlined.Settings,
                    contentDescription = "设置",
                    tint = colors.ink,
                )
            }
        }

        if (state.dayKey.isNotEmpty()) {
            Text(
                text = state.dayKey.replace("-", "."),
                style = LuminousTypography.eyebrow,
                color = colors.muted,
            )
        }

        when {
            state.isLoading -> {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(vertical = LuminousSpacing.extraLarge),
                    contentAlignment = Alignment.Center,
                ) {
                    CircularProgressIndicator(color = colors.forest)
                }
            }
            state.shutter?.state == ShutterState.PENDING_REVEAL -> {
                PendingRevealStage(
                    revealTimeLabel = state.revealTimeLabel,
                )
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
                ConsumedNoPhotoStage(isDeleted = state.shutter?.state == ShutterState.DELETED)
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
            Text(
                text = msg,
                style = LuminousTypography.supporting,
                color = colors.danger,
            )
        }
    }

    candidateToConfirm?.let { candidate ->
        AlertDialog(
            onDismissRequest = { candidateToConfirm = null },
            title = { Text("确认今日灵光", style = LuminousTypography.section) },
            text = {
                Text(
                    "选定「${candidate.title}」后，今日命题将固定且不可更换。",
                    style = LuminousTypography.supporting,
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    viewModel.confirmChoice(candidate.id)
                    candidateToConfirm = null
                }) {
                    Text("确定")
                }
            },
            dismissButton = {
                TextButton(onClick = { candidateToConfirm = null }) {
                    Text("再看看")
                }
            },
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
            }
            LuminousDivider()
            PrimaryCameraButton(onOpenCamera = onOpenCamera)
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
                dailyPrompt.candidates.forEach { candidate ->
                    val type = ThemeType.fromRaw(candidate.type)
                    Surface(
                        shape = RoundedCornerShape(LuminousRadius.medium),
                        color = colors.moss,
                        border = BorderStroke(1.dp, colors.divider),
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { onSelectCandidate(candidate) },
                    ) {
                        Column(
                            modifier = Modifier.padding(LuminousSpacing.medium),
                            verticalArrangement = Arrangement.spacedBy(LuminousSpacing.unit),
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
                                style = LuminousTypography.supporting,
                                color = colors.muted,
                            )
                        }
                    }
                }
            }
        }
        else -> {
            val prompt = dailyPrompt.prompt
            val type = ThemeType.fromRaw(prompt.type)
            val eyebrow = if (prompt.isSpecial == true) {
                "SPECIAL INSPIRATION / 特别灵光"
            } else {
                "${type.englishName} / ${type.chineseName}"
            }
            Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small)) {
                Text(
                    text = eyebrow,
                    style = LuminousTypography.eyebrow,
                    color = if (prompt.isSpecial == true) colors.filmBrown else colors.muted,
                )
                Text(
                    text = prompt.title,
                    style = LuminousTypography.prompt,
                    color = colors.ink,
                )
                Text(
                    text = prompt.hint,
                    style = LuminousTypography.supporting,
                    color = colors.muted,
                )
            }
            LuminousDivider()
            PrimaryCameraButton(onOpenCamera = onOpenCamera)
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
            border = BorderStroke(1.dp, colors.divider),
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
            style = LuminousTypography.supporting,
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
                contentScale = ContentScale.FillWidth,
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable(onClick = onOpenDetail),
            )
        }
        Text(
            text = title,
            style = LuminousTypography.prompt,
            color = colors.ink,
        )
        LuminousDivider()
        Button(
            onClick = onOpenDetail,
            colors = ButtonDefaults.buttonColors(
                containerColor = colors.forest,
                contentColor = colors.paper,
            ),
            shape = RoundedCornerShape(LuminousRadius.pill),
            contentPadding = PaddingValues(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.medium),
        ) {
            Text(text = "查看今日作品", style = LuminousTypography.control)
        }
        Text(
            text = "今天的世界，已被收藏。",
            style = LuminousTypography.supporting,
            color = colors.muted,
        )
    }
}

@Composable
private fun ConsumedNoPhotoStage(isDeleted: Boolean) {
    val colors = LuminousTheme.colors
    Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small)) {
        Text(
            text = "TODAY'S SHUTTER / 今日快门",
            style = LuminousTypography.eyebrow,
            color = colors.muted,
        )
        Text(
            text = if (isDeleted) "今日作品已删除" else "今日快门已使用",
            style = LuminousTypography.section,
            color = colors.ink,
        )
        Text(
            text = "每个自然日仅提供一次快门机会，删除或失败不会恢复今日资格。明天再见。",
            style = LuminousTypography.supporting,
            color = colors.muted,
        )
    }
}

@Composable
private fun PrimaryCameraButton(onOpenCamera: () -> Unit) {
    val colors = LuminousTheme.colors
    Button(
        onClick = onOpenCamera,
        colors = ButtonDefaults.buttonColors(
            containerColor = colors.forest,
            contentColor = colors.paper,
        ),
        shape = RoundedCornerShape(LuminousRadius.pill),
        contentPadding = PaddingValues(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.medium),
    ) {
        Text(text = "前往拍摄", style = LuminousTypography.control)
    }
}
