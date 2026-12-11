package app.luminous.features.photodetail

import android.content.Intent
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.Redo
import androidx.compose.material.icons.automirrored.rounded.Undo
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material.icons.outlined.Tune
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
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
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.FileProvider
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography
import app.luminous.models.InspirationMode

@Composable
fun PhotoDetailScreen(
    viewModel: PhotoDetailViewModel,
    onBack: () -> Unit,
    onOpenArchive: () -> Unit,
) {
    val context = LocalContext.current
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val colors = LuminousTheme.colors
    var confirmDelete by remember { mutableStateOf(false) }

    LaunchedEffect(state.isDeleted) {
        if (state.isDeleted) onBack()
    }

    LaunchedEffect(state.exportFile) {
        val file = state.exportFile ?: return@LaunchedEffect
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
        val shareIntent = Intent(Intent.ACTION_SEND).apply {
            type = "image/jpeg"
            putExtra(Intent.EXTRA_STREAM, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        context.startActivity(Intent.createChooser(shareIntent, "分享作品"))
        viewModel.consumeExportFile()
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(LuminousSpacing.large),
        verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(onClick = onBack) {
                Icon(
                    imageVector = Icons.AutoMirrored.Rounded.ArrowBack,
                    contentDescription = "返回",
                    tint = colors.ink,
                )
            }
            Text(
                text = state.dayKey.replace("-", "."),
                style = LuminousTypography.eyebrow,
                color = colors.muted,
            )
            Row {
                if (state.artwork != null && !state.isEditing) {
                    IconButton(onClick = { viewModel.startEditing() }) {
                        Icon(Icons.Outlined.Tune, contentDescription = "调整画质", tint = colors.ink)
                    }
                    IconButton(onClick = { viewModel.exportPhoto() }) {
                        Icon(Icons.Outlined.Share, contentDescription = "导出分享", tint = colors.ink)
                    }
                    IconButton(onClick = { confirmDelete = true }) {
                        Icon(Icons.Outlined.Delete, contentDescription = "删除", tint = colors.danger)
                    }
                }
            }
        }

        if (state.isLoading) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(vertical = LuminousSpacing.extraLarge),
                contentAlignment = Alignment.Center,
            ) {
                CircularProgressIndicator(color = colors.forest)
            }
        } else {
            val bitmap = state.renderedBitmap
            if (bitmap != null) {
                Image(
                    bitmap = bitmap.asImageBitmap(),
                    contentDescription = state.prompt?.prompt?.title ?: "今日作品",
                    contentScale = ContentScale.FillWidth,
                    modifier = Modifier.fillMaxWidth(),
                )
            } else {
                Text(
                    text = "该日期暂无本地照片文件。",
                    style = LuminousTypography.supporting,
                    color = colors.muted,
                )
            }

            if (state.isEditing) {
                LuminousDivider()
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Row {
                        IconButton(onClick = { viewModel.undo() }, enabled = state.canUndo) {
                            Icon(Icons.AutoMirrored.Rounded.Undo, contentDescription = "撤销", tint = if (state.canUndo) colors.ink else colors.divider)
                        }
                        IconButton(onClick = { viewModel.redo() }, enabled = state.canRedo) {
                            Icon(Icons.AutoMirrored.Rounded.Redo, contentDescription = "重做", tint = if (state.canRedo) colors.ink else colors.divider)
                        }
                    }
                    Row {
                        TextButton(onClick = { viewModel.cancelEditing() }) {
                            Text("取消", color = colors.muted)
                        }
                        TextButton(onClick = { viewModel.saveEditing() }) {
                            Text("保存", color = colors.forest)
                        }
                    }
                }

                AdjustmentSlider(
                    label = "曝光",
                    value = state.adjustments.exposure,
                    range = -1.5f..1.5f,
                    onChange = { viewModel.updateAdjustments(state.adjustments.copy(exposure = it)) },
                )
                AdjustmentSlider(
                    label = "对比度",
                    value = state.adjustments.contrast,
                    range = 0.7f..1.4f,
                    onChange = { viewModel.updateAdjustments(state.adjustments.copy(contrast = it)) },
                )
                AdjustmentSlider(
                    label = "饱和度",
                    value = state.adjustments.saturation,
                    range = 0.5f..1.5f,
                    onChange = { viewModel.updateAdjustments(state.adjustments.copy(saturation = it)) },
                )
                AdjustmentSlider(
                    label = "色温",
                    value = state.adjustments.warmth,
                    range = -1f..1f,
                    onChange = { viewModel.updateAdjustments(state.adjustments.copy(warmth = it)) },
                )
            } else if (state.artwork != null) {
                LuminousDivider()
                val title = if (state.prompt?.mode == InspirationMode.FREESTYLE) {
                    "无题"
                } else {
                    state.prompt?.prompt?.title ?: "今日作品"
                }
                Text(text = title, style = LuminousTypography.detailPrompt, color = colors.ink)
                state.filmProfile?.let { profile ->
                    Text(
                        text = "${profile.name} · ISO ${profile.virtualISO}",
                        style = LuminousTypography.eyebrow,
                        color = colors.muted,
                    )
                }
                OutlinedButton(onClick = onOpenArchive) {
                    Text("查看瞬间档案", style = LuminousTypography.control, color = colors.ink)
                }
            }
        }

        state.errorMessage?.let { msg ->
            Text(text = msg, style = LuminousTypography.supporting, color = colors.danger)
        }
    }

    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text("删除作品", style = LuminousTypography.section) },
            text = {
                Text(
                    "删除后无法在 App 内恢复，且不会恢复当日快门拍摄资格。",
                    style = LuminousTypography.supporting,
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    confirmDelete = false
                    viewModel.deletePhoto()
                }) {
                    Text("删除", color = colors.danger)
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmDelete = false }) {
                    Text("取消")
                }
            },
        )
    }
}

@Composable
private fun AdjustmentSlider(
    label: String,
    value: Float,
    range: ClosedFloatingPointRange<Float>,
    onChange: (Float) -> Unit,
) {
    val colors = LuminousTheme.colors
    Column {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text(text = label, style = LuminousTypography.supporting, color = colors.ink)
            Text(text = String.format("%.2f", value), style = LuminousTypography.eyebrow, color = colors.muted)
        }
        Slider(
            value = value,
            onValueChange = onChange,
            valueRange = range,
            colors = SliderDefaults.colors(
                thumbColor = colors.forest,
                activeTrackColor = colors.forest,
            ),
        )
    }
}
