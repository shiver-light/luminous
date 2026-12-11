package app.luminous.features.settings

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.luminous.core.storage.DevelopmentMode
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousRadius
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTypography
import app.luminous.models.InspirationMode

@Composable
fun SettingsScreen(
    viewModel: SettingsViewModel,
    onBack: () -> Unit,
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val colors = LuminousTheme.colors

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(LuminousSpacing.large),
        verticalArrangement = Arrangement.spacedBy(LuminousSpacing.large),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onBack) {
                Icon(
                    imageVector = Icons.AutoMirrored.Rounded.ArrowBack,
                    contentDescription = "返回",
                    tint = colors.ink,
                )
            }
            Text(text = "设置", style = LuminousTypography.section, color = colors.ink)
        }

        LuminousDivider()

        // 1. 灵感模式
        Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small)) {
            Text(
                text = "INSPIRATION / 灵感模式",
                style = LuminousTypography.eyebrow,
                color = colors.muted,
            )
            Text(
                text = "今日模式：${state.todayMode.title}。更改后的新模式将在下一个自然日生效。",
                style = LuminousTypography.supporting,
                color = colors.muted,
            )
            InspirationMode.entries.forEach { mode ->
                SelectionRow(
                    title = mode.title,
                    subtitle = mode.summary,
                    selected = state.settings.inspirationMode == mode,
                    onClick = { viewModel.selectInspirationMode(mode) },
                )
            }
        }

        LuminousDivider()

        // 2. 显影方式
        Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small)) {
            Text(
                text = "DEVELOPMENT / 显影设置",
                style = LuminousTypography.eyebrow,
                color = colors.muted,
            )
            DevelopmentMode.entries.forEach { mode ->
                SelectionRow(
                    title = mode.title,
                    subtitle = mode.summary,
                    selected = state.settings.developmentMode == mode,
                    onClick = { viewModel.selectDevelopmentMode(mode) },
                )
            }
            if (state.settings.developmentMode == DevelopmentMode.DELAYED) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = LuminousSpacing.unit),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = "默认揭晓时间：${String.format("%02d:%02d", state.settings.revealHour, state.settings.revealMinute)}",
                        style = LuminousTypography.supporting,
                        color = colors.ink,
                    )
                    Row {
                        TextButton(onClick = { viewModel.adjustRevealHour(-1) }) {
                            Text("-1h", color = colors.forest)
                        }
                        TextButton(onClick = { viewModel.adjustRevealHour(1) }) {
                            Text("+1h", color = colors.forest)
                        }
                    }
                }
            }
        }

        if (state.filmPresets.isNotEmpty()) {
            LuminousDivider()

            // 3. 默认胶片
            Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small)) {
                Text(
                    text = "FILM STOCK / 默认胶片",
                    style = LuminousTypography.eyebrow,
                    color = colors.muted,
                )
                state.filmPresets.forEach { preset ->
                    SelectionRow(
                        title = "${preset.name} · ISO ${preset.virtualISO}",
                        subtitle = "${preset.eraLabel} · ${preset.subtitle}",
                        selected = state.settings.defaultFilmPresetId == preset.id,
                        onClick = { viewModel.selectDefaultFilmPreset(preset.id) },
                    )
                }
            }
        }

        LuminousDivider()

        // 4. 瞬间档案隐私开关
        Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small)) {
            Text(
                text = "MOMENT ARCHIVE / 瞬间档案隐私",
                style = LuminousTypography.eyebrow,
                color = colors.muted,
            )
            ToggleRow(
                title = "记录拍摄姿态",
                subtitle = "记录拍摄仰角与方向（仅本机计算）",
                checked = state.settings.recordOrientation,
                onCheckedChange = viewModel::setRecordOrientation,
            )
            ToggleRow(
                title = "记录拍摄位置",
                subtitle = "默认关闭，开启后仅用于本机档案展示（Phase 3+ 接入定位）",
                checked = state.settings.recordLocation,
                onCheckedChange = viewModel::setRecordLocation,
            )
            ToggleRow(
                title = "记录当时天气",
                subtitle = "默认关闭（暂不支持离线天气，不可用时自动隐藏）",
                checked = state.settings.recordWeather,
                onCheckedChange = viewModel::setRecordWeather,
            )
        }

        LuminousDivider()

        // 5. 本地存储与导出缓存
        Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.small)) {
            Text(
                text = "STORAGE / 本地存储",
                style = LuminousTypography.eyebrow,
                color = colors.muted,
            )
            Text(
                text = "已占用空间：${state.storageUsageText}",
                style = LuminousTypography.supporting,
                color = colors.ink,
            )
            OutlinedButton(onClick = { viewModel.clearExportCache() }) {
                Text(text = "清理临时导出缓存", style = LuminousTypography.control, color = colors.ink)
            }
            state.cacheStatusMessage?.let { msg ->
                Text(text = msg, style = LuminousTypography.supporting, color = colors.muted)
            }
        }
    }
}

@Composable
private fun SelectionRow(
    title: String,
    subtitle: String,
    selected: Boolean,
    onClick: () -> Unit,
) {
    val colors = LuminousTheme.colors
    Surface(
        shape = RoundedCornerShape(LuminousRadius.small),
        color = if (selected) colors.moss else colors.paper,
        border = BorderStroke(1.dp, if (selected) colors.forest else colors.divider),
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick),
    ) {
        Row(
            modifier = Modifier.padding(LuminousSpacing.medium),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(2.dp),
            ) {
                Text(text = title, style = LuminousTypography.control, color = colors.ink)
                Text(text = subtitle, style = LuminousTypography.supporting, color = colors.muted)
            }
            if (selected) {
                Icon(
                    imageVector = Icons.Rounded.Check,
                    contentDescription = "已选中",
                    tint = colors.forest,
                )
            }
        }
    }
}

@Composable
private fun ToggleRow(
    title: String,
    subtitle: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
) {
    val colors = LuminousTheme.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = LuminousSpacing.unit),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(
            modifier = Modifier
                .weight(1f)
                .padding(end = LuminousSpacing.medium),
        ) {
            Text(text = title, style = LuminousTypography.control, color = colors.ink)
            Text(text = subtitle, style = LuminousTypography.supporting, color = colors.muted)
        }
        Switch(
            checked = checked,
            onCheckedChange = onCheckedChange,
            colors = SwitchDefaults.colors(
                checkedThumbColor = colors.paper,
                checkedTrackColor = colors.toggleOn,
            ),
        )
    }
}
