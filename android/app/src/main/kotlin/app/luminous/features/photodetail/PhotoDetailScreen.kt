package app.luminous.features.photodetail

import android.content.Intent
import app.luminous.core.seasonal.DevelopmentState
import app.luminous.core.seasonal.SeasonalDevelopmentMode
import app.luminous.core.seasonal.TemperatureResponseProfile
import app.luminous.core.seasonal.TemperatureSource
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.Redo
import androidx.compose.material.icons.automirrored.rounded.Undo
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.luminous.designsystem.LuminousConfirmationDialog
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousIcons
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTextButton
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTopBar
import app.luminous.designsystem.LuminousTypography
import app.luminous.features.home.InspirationThemeRenderer
import app.luminous.features.home.ThemeRenderMode
import app.luminous.models.InspirationMode
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

@Composable
fun PhotoDetailScreen(
    viewModel: PhotoDetailViewModel,
    initialTarget: String = "mine",
    onBack: () -> Unit,
    onOpenArchive: () -> Unit,
) {
    val context = LocalContext.current
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val colors = LuminousTheme.colors
    var confirmDelete by remember { mutableStateOf(false) }
    var selectedFramePage by remember(state.dayKey, initialTarget, state.composedFrames.size) {
        val count = state.composedFrames.size
        val idx = when (initialTarget) {
            "partner" -> if (count == 2) 1 else 0
            "role01" -> if (count >= 2) 1 else 0
            "role02" -> if (count >= 3) 2 else if (count == 2) 1 else 0
            else -> 0
        }
        mutableStateOf(idx)
    }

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
            .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.medium),
        verticalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
    ) {
        LuminousTopBar(
            onBack = onBack,
            trailing = {
                val isPartnerReadOnly = (state.composedFrames.size == 2 && selectedFramePage == 1)
                if (state.artwork != null && !state.isEditing && !isPartnerReadOnly) {
                    IconButton(onClick = { viewModel.startEditing() }) {
                        Icon(LuminousIcons.Tune, contentDescription = "调整画质", tint = colors.ink, modifier = Modifier.size(LuminousIcons.iconSize))
                    }
                    IconButton(onClick = { viewModel.exportPhoto() }) {
                        Icon(LuminousIcons.Share, contentDescription = "导出分享", tint = colors.ink, modifier = Modifier.size(LuminousIcons.iconSize))
                    }
                    IconButton(onClick = { confirmDelete = true }) {
                        Icon(LuminousIcons.Delete, contentDescription = "删除", tint = colors.danger, modifier = Modifier.size(LuminousIcons.iconSize))
                    }
                }
            },
        )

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
            val frames = state.composedFrames
            if (frames.size >= 2 && !state.isEditing) {
                val safeIndex = selectedFramePage.coerceIn(0, frames.lastIndex)
                val defaultLabels = if (frames.size == 2) {
                    listOf("01 / ME", "02 / YOU")
                } else {
                    listOf("01 共同作品", "02 第一张原片", "03 第二张原片")
                }
                val labels = if (state.composedFrameLabels.size == frames.size) {
                    state.composedFrameLabels
                } else {
                    defaultLabels
                }
                Column(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Image(
                        bitmap = frames[safeIndex].asImageBitmap(),
                        contentDescription = labels[safeIndex],
                        contentScale = ContentScale.Fit,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            for (idx in frames.indices) {
                                Box(
                                    modifier = Modifier
                                        .size(if (idx == safeIndex) 7.dp else 5.dp)
                                        .clip(CircleShape)
                                        .background(if (idx == safeIndex) colors.ink else colors.muted.copy(alpha = 0.35f))
                                        .clickable { selectedFramePage = idx },
                                )
                            }
                        }
                        Text(
                            text = labels[safeIndex],
                            style = LuminousTypography.eyebrow,
                            color = colors.muted,
                        )
                    }
                }
            } else {
                val bitmap = state.renderedBitmap
                if (bitmap != null) {
                    Image(
                        bitmap = bitmap.asImageBitmap(),
                        contentDescription = state.prompt?.prompt?.title ?: "今日作品",
                        contentScale = ContentScale.Fit,
                        modifier = Modifier.fillMaxWidth(),
                    )
                } else {
                    Text(
                        text = "该日期暂无本地照片文件。",
                        style = LuminousTypography.supporting,
                        color = colors.muted,
                    )
                }
            }

            if (state.isEditing) {
                LuminousDivider(subtle = true)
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
                        LuminousTextButton(text = "取消", color = colors.muted, onClick = { viewModel.cancelEditing() })
                        LuminousTextButton(text = "保存", color = colors.forest, onClick = { viewModel.saveEditing() })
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
                val work = state.acrossTimeWork
                val title = when {
                    work?.state == app.luminous.core.acrosstime.AcrossTimeWorkState.COMPLETED ->
                        work.pairedPromptSnapshot?.title ?: "跨日作品"
                    state.prompt?.mode == InspirationMode.FREESTYLE -> "无题"
                    else -> state.prompt?.prompt?.title ?: "今日作品"
                }
                val captureTime = Instant.ofEpochMilli(state.artwork!!.capturedAtEpochMillis)
                    .atZone(ZoneId.systemDefault())
                    .toLocalTime()
                    .format(DateTimeFormatter.ofPattern("HH:mm"))

                Text(
                    text = if (work?.state == app.luminous.core.acrosstime.AcrossTimeWorkState.COMPLETED) {
                        "${work.format.englishName} · ${work.firstCaptureDate.replace("-", ".")} — ${(work.secondCaptureDate ?: state.dayKey).replace("-", ".")}"
                    } else {
                        "${state.dayKey.replace("-", ".")} · $captureTime"
                    },
                    style = LuminousTypography.mono,
                    color = colors.muted,
                )
                Text(text = title, style = LuminousTypography.pageTitle, color = colors.ink)
                work?.pairedPromptSnapshot?.let { paired ->
                    Text(
                        text = "01 · ${paired.firstPrompt}    02 · ${paired.secondPrompt}",
                        style = LuminousTypography.supporting,
                        color = colors.muted,
                    )
                }

                state.prompt?.let { p ->
                    if (p.mode != InspirationMode.FREESTYLE) {
                        InspirationThemeRenderer(
                            theme = p.prompt,
                            mode = ThemeRenderMode.DETAIL,
                        )
                    }
                }

                val summaryItems = buildList {
                    val moment = state.moment
                    val orientation = moment?.orientation?.takeIf { it.isValid }
                    orientation?.normalizedAzimuth?.let { az ->
                        val dir = orientation.chineseDirection ?: ""
                        add("DIRECTION" to "$dir ${kotlin.math.round(az).toInt()}°".trim())
                    }
                    orientation?.let {
                        add("ORIENTATION" to "${it.perspectiveCategory.chineseTitle} ${kotlin.math.round(kotlin.math.abs(it.elevationDegrees)).toInt()}°")
                    }
                    moment?.lightPeriod?.let { period ->
                        add("LIGHT" to period.chineseName)
                    }
                    if (size < 3) {
                        moment?.lunar?.let { add("LUNAR" to it.phase.chineseName) }
                    }
                    if (size < 3) {
                        state.filmProfile?.let { profile ->
                            val dev = moment?.developmentSnapshot?.takeIf {
                                it.mode != SeasonalDevelopmentMode.STANDARD.id &&
                                    TemperatureResponseProfile.isSupportedPolaroid(it.filmStockId)
                            }
                            val label = if (dev != null) {
                                val tag = DevelopmentState.fromId(dev.developmentState).titleEn.uppercase()
                                if (dev.temperatureSource == TemperatureSource.ACTUAL.id && dev.temperatureCelsius != null) {
                                    "${profile.name} · ${dev.temperatureCelsius.toInt()}°C · $tag"
                                } else {
                                    "${profile.name} · SIMULATED $tag"
                                }
                            } else {
                                profile.name
                            }
                            add("FILM" to label)
                        }
                    }
                    if (size < 3) {
                        state.artwork?.archiveNumber?.let { add("ARCHIVE" to String.format("NO.%03d", it)) }
                    }
                }.take(3)
                if (summaryItems.size >= 2) {
                    LuminousDivider(subtle = true)
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.medium),
                    ) {
                        summaryItems.forEach { (label, value) ->
                            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(text = label, style = LuminousTypography.eyebrow, color = colors.muted)
                                Text(text = value, style = LuminousTypography.control, color = colors.ink)
                            }
                        }
                    }
                }

                LuminousDivider(subtle = true)
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable(onClick = onOpenArchive)
                        .padding(vertical = LuminousSpacing.small),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(text = "瞬间档案", style = LuminousTypography.control, color = colors.ink)
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(LuminousSpacing.small),
                    ) {
                        if (summaryItems.size == 1) {
                            Text(
                                text = summaryItems.first().second,
                                style = LuminousTypography.caption,
                                color = colors.muted,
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
            }
        }

        state.errorMessage?.let { msg ->
            Text(text = msg, style = LuminousTypography.supporting, color = colors.danger)
        }
        Spacer(modifier = Modifier.height(LuminousSpacing.large))
    }

    if (confirmDelete) {
        LuminousConfirmationDialog(
            title = "删除作品",
            message = "删除后无法在 App 内恢复，且不会恢复当日快门拍摄资格。",
            confirmText = "删除",
            isDestructive = true,
            onConfirm = {
                confirmDelete = false
                viewModel.deletePhoto()
            },
            onDismiss = { confirmDelete = false },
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
            Text(text = String.format("%.2f", value), style = LuminousTypography.mono, color = colors.muted)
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
