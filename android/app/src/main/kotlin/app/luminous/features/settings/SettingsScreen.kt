package app.luminous.features.settings

import android.app.TimePickerDialog
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.luminous.core.storage.DevelopmentMode
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousSectionHeader
import app.luminous.designsystem.LuminousSelectionRow
import app.luminous.designsystem.LuminousSettingsRow
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousSwitch
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTopBar
import app.luminous.designsystem.LuminousTypography
import app.luminous.models.InspirationMode

@Composable
fun SettingsScreen(
    viewModel: SettingsViewModel,
    onBack: () -> Unit,
    onOpenAppearance: () -> Unit = {},
) {
    val context = LocalContext.current
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val colors = LuminousTheme.colors

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.medium),
    ) {
        LuminousTopBar(onBack = onBack)

        Spacer(modifier = Modifier.height(LuminousSpacing.small))

        // Editorial Page Header
        Text(
            text = "LUMINOUS / SETTINGS",
            style = LuminousTypography.eyebrow,
            color = colors.muted,
        )
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(
            text = "设置",
            style = LuminousTypography.pageTitle,
            color = colors.ink,
        )
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(
            text = "让灵光以你喜欢的方式出现。",
            style = LuminousTypography.supporting,
            color = colors.muted,
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        // 00 / APPEARANCE
        LuminousSectionHeader(number = "00", englishTitle = "APPEARANCE")
        LuminousSettingsRow(
            title = "外观与布局",
            subtitle = "选择你喜欢的方式，观看每一天。",
            trailingValue = "${state.settings.appearance.chineseName}",
            onClick = onOpenAppearance,
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        // 01 / CREATION
        LuminousSectionHeader(number = "01", englishTitle = "CREATION")
        Text(
            text = "今日实际生效：${state.todayMode.title}（新选择将于下一个自然日生效）",
            style = LuminousTypography.caption,
            color = colors.muted,
            modifier = Modifier.padding(bottom = LuminousSpacing.small),
        )
        InspirationMode.entries.forEachIndexed { index, mode ->
            LuminousSelectionRow(
                title = mode.title,
                subtitle = mode.summary,
                selected = state.settings.inspirationMode == mode,
                onClick = { viewModel.selectInspirationMode(mode) },
            )
            if (index < InspirationMode.entries.lastIndex) {
                LuminousDivider(subtle = true)
            }
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        // 02 / DEVELOPMENT
        LuminousSectionHeader(number = "02", englishTitle = "DEVELOPMENT")
        val isDelayed = state.settings.developmentMode == DevelopmentMode.DELAYED
        LuminousSettingsRow(
            title = "延迟显影",
            subtitle = if (isDelayed) "留待今日设定时间再揭晓作品" else "当前为立即显影",
            trailing = {
                LuminousSwitch(
                    checked = isDelayed,
                    onCheckedChange = { enabled ->
                        viewModel.selectDevelopmentMode(
                            if (enabled) DevelopmentMode.DELAYED else DevelopmentMode.INSTANT,
                        )
                    },
                )
            },
        )
        if (isDelayed) {
            LuminousDivider(subtle = true)
            val timeFormatted = String.format(
                "%02d:%02d",
                state.settings.revealHour,
                state.settings.revealMinute,
            )
            LuminousSettingsRow(
                title = "显影时间",
                subtitle = "晚于这个时间拍摄，将立即显影。",
                trailingValue = timeFormatted,
                onClick = {
                    TimePickerDialog(
                        context,
                        { _, hour, minute ->
                            viewModel.setRevealTime(hour, minute)
                        },
                        state.settings.revealHour,
                        state.settings.revealMinute,
                        true,
                    ).show()
                },
            )
        }

        if (state.filmPresets.isNotEmpty()) {
            Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

            // 03 / FILM STOCK
            LuminousSectionHeader(number = "03", englishTitle = "FILM STOCK")
            state.filmPresets.forEachIndexed { index, preset ->
                LuminousSelectionRow(
                    title = "${preset.name} · ISO ${preset.virtualISO}",
                    subtitle = "${preset.eraLabel} · ${preset.subtitle}",
                    selected = state.settings.defaultFilmPresetId == preset.id,
                    onClick = { viewModel.selectDefaultFilmPreset(preset.id) },
                )
                if (index < state.filmPresets.lastIndex) {
                    LuminousDivider(subtle = true)
                }
            }
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        // 04 / ARCHIVE & STORAGE
        LuminousSectionHeader(number = "04", englishTitle = "ARCHIVE & STORAGE")
        LuminousSettingsRow(
            title = "记录拍摄姿态",
            subtitle = "记录拍摄仰角与方向（仅本机计算）",
            trailing = {
                LuminousSwitch(
                    checked = state.settings.recordOrientation,
                    onCheckedChange = viewModel::setRecordOrientation,
                )
            },
        )
        LuminousDivider(subtle = true)
        LuminousSettingsRow(
            title = "记录拍摄位置",
            subtitle = "默认关闭，仅用于本机档案展示",
            trailing = {
                LuminousSwitch(
                    checked = state.settings.recordLocation,
                    onCheckedChange = viewModel::setRecordLocation,
                )
            },
        )
        LuminousDivider(subtle = true)
        LuminousSettingsRow(
            title = "记录当时天气",
            subtitle = "默认关闭，不可用时自动隐藏",
            trailing = {
                LuminousSwitch(
                    checked = state.settings.recordWeather,
                    onCheckedChange = viewModel::setRecordWeather,
                )
            },
        )
        LuminousDivider(subtle = true)
        LuminousSettingsRow(
            title = "本机占用",
            trailingValue = state.storageUsageText,
        )
        LuminousDivider(subtle = true)
        LuminousSettingsRow(
            title = "清理临时导出缓存",
            subtitle = state.cacheStatusMessage ?: "仅清理分享导出的临时副本",
            onClick = { viewModel.clearExportCache() },
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        // 05 / INFORMATION
        LuminousSectionHeader(number = "05", englishTitle = "INFORMATION")
        Column(verticalArrangement = Arrangement.spacedBy(LuminousSpacing.unit)) {
            Text(
                text = "灵光摄影 Luminous",
                style = LuminousTypography.control,
                color = colors.ink,
            )
            Text(
                text = "每天一个命题，一次快门，一首无字的诗。所有照片与元数据仅保存在本机。",
                style = LuminousTypography.caption,
                color = colors.muted,
            )
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
    }
}
