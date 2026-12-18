package app.luminous.features.settings

import android.app.TimePickerDialog
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import app.luminous.core.together.TogetherCoordinator
import app.luminous.features.prologue.PrologueCoordinator
import kotlinx.coroutines.launch
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.luminous.BuildConfig
import app.luminous.core.storage.DevelopmentMode
import app.luminous.designsystem.LuminousConfirmationDialog
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousSectionHeader
import app.luminous.designsystem.LuminousSettingsRow
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousSwitch
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTopBar
import app.luminous.designsystem.LuminousTypography

@Composable
fun SettingsScreen(
    viewModel: SettingsViewModel,
    togetherCoordinator: TogetherCoordinator? = null,
    prologueCoordinator: PrologueCoordinator? = null,
    onBack: () -> Unit,
    onOpenProfile: () -> Unit = {},
    onOpenAppearance: () -> Unit = {},
    onOpenInspirationMode: () -> Unit = {},
    onOpenDevelopment: () -> Unit = {},
    onOpenPaper: () -> Unit = {},
    onOpenBetweenUs: () -> Unit = {},
    onOpenSharedPrivacy: () -> Unit = {},
    onOpenSeasonalDevelopment: () -> Unit = {},
    onOpenMomentArchiveSettings: () -> Unit = {},
    onOpenStorage: () -> Unit = {},
    onOpenPrivacy: () -> Unit = {},
    onOpenAbout: () -> Unit = {},
    onOpenDeveloperTools: () -> Unit = {},
    onOpenServerConnection: () -> Unit = {},
    onOpenPairingDebug: () -> Unit = {},
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val colors = LuminousTheme.colors
    val scope = rememberCoroutineScope()
    val togetherState = togetherCoordinator?.uiState?.collectAsStateWithLifecycle()?.value
    val userProfile = togetherState?.userProfile ?: app.luminous.core.auth.UserProfile()
    val prologueEnabled = prologueCoordinator?.isEnabled?.collectAsStateWithLifecycle()?.value ?: true

    androidx.compose.runtime.LaunchedEffect(Unit) {
        viewModel.refreshStorage()
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.medium),
    ) {
        LuminousTopBar(onBack = onBack)

        Spacer(modifier = Modifier.height(LuminousSpacing.small))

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
        Spacer(modifier = Modifier.height(LuminousSpacing.small))
        Text(
            text = "让灵光以你喜欢的方式出现。",
            style = LuminousTypography.supporting,
            color = colors.muted,
        )

        Spacer(modifier = Modifier.height(34.dp))

        // 01 / PERSONAL
        LuminousSectionHeader(number = "01", englishTitle = "PERSONAL", accessibilityTitle = "个人设置")
        if (togetherCoordinator != null) {
            val sanitizedNick = app.luminous.core.auth.DisplayNameResolver.sanitizeNickname(userProfile.nickname)
            LuminousSettingsRow(
                title = "个人资料",
                subtitle = sanitizedNick ?: "未设置",
                navigationIcon = app.luminous.designsystem.LuminousIcons.ArrowUpRight,
                onClick = onOpenProfile,
            )
            LuminousDivider(subtle = true)
        }
        LuminousSettingsRow(
            title = "外观",
            subtitle = "${state.settings.appearance.chineseName} · ${state.settings.appearance.englishName}",
            navigationIcon = app.luminous.designsystem.LuminousIcons.ArrowUpRight,
            onClick = onOpenAppearance,
        )
        if (prologueCoordinator != null) {
            LuminousDivider(subtle = true)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 54.dp)
                    .padding(vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = "序言",
                    style = LuminousTypography.control.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.Normal),
                    color = colors.ink,
                    modifier = Modifier
                        .weight(1f)
                        .clickable { prologueCoordinator.presentPreview() }
                        .semantics { contentDescription = "预览序言" }
                        .padding(vertical = 4.dp),
                )
                androidx.compose.foundation.layout.Box(
                    modifier = Modifier.semantics { contentDescription = "每日启动展示序言" },
                ) {
                    LuminousSwitch(
                        checked = prologueEnabled,
                        onCheckedChange = { prologueCoordinator.setEnabled(it) },
                    )
                }
            }
        }

        Spacer(modifier = Modifier.height(34.dp))

        // 02 / PHOTOGRAPHY
        LuminousSectionHeader(number = "02", englishTitle = "PHOTOGRAPHY", accessibilityTitle = "摄影设置")
        val inspirationSummary = if (state.todayMode != state.settings.inspirationMode) {
            "${state.settings.inspirationMode.title}（今日仍为${state.todayMode.title}，明日起生效）"
        } else {
            state.settings.inspirationMode.title
        }
        LuminousSettingsRow(
            title = "灵感模式",
            subtitle = inspirationSummary,
            navigationIcon = app.luminous.designsystem.LuminousIcons.ArrowUpRight,
            onClick = onOpenInspirationMode,
        )
        LuminousDivider(subtle = true)
        LuminousSettingsRow(
            title = "按下快门前确认",
            trailing = {
                LuminousSwitch(
                    checked = state.settings.shutterWarning,
                    onCheckedChange = viewModel::setShutterWarning,
                )
            },
        )
        LuminousDivider(subtle = true)
        val isDelayed = state.settings.developmentMode == DevelopmentMode.DELAYED
        val devSummary = if (isDelayed) {
            val formatted = String.format("%02d:%02d", state.settings.revealHour, state.settings.revealMinute)
            "每日 $formatted 揭晓"
        } else {
            "即刻显影"
        }
        LuminousSettingsRow(
            title = "显影",
            subtitle = devSummary,
            navigationIcon = app.luminous.designsystem.LuminousIcons.ArrowUpRight,
            onClick = onOpenDevelopment,
        )
        LuminousDivider(subtle = true)
        val paperSummary = if (state.settings.autoPaperEnabled) {
            val tpl = app.luminous.core.imaging.AutoPaperTemplateId.fromId(state.settings.autoPaperTemplateId)
            "${tpl.title} · ${tpl.subtitle}"
        } else {
            "仅原生相纸"
        }
        LuminousSettingsRow(
            title = "胶片与相纸",
            subtitle = paperSummary,
            navigationIcon = app.luminous.designsystem.LuminousIcons.ArrowUpRight,
            onClick = onOpenPaper,
        )
        LuminousDivider(subtle = true)
        LuminousSettingsRow(
            title = "瞬间档案",
            subtitle = "方向、光照、天气与天空",
            navigationIcon = app.luminous.designsystem.LuminousIcons.ArrowUpRight,
            onClick = onOpenMomentArchiveSettings,
        )

        if (togetherCoordinator != null && togetherState != null) {
            Spacer(modifier = Modifier.height(34.dp))
            // 03 / BETWEEN US
            LuminousSectionHeader(number = "03", englishTitle = "BETWEEN US", accessibilityTitle = "彼此")
            val partnerSubtitle = when {
                togetherState.isPaired -> "与 ${togetherState.partnerDisplayInitial} 共同摄影"
                togetherState.relationshipState == app.luminous.core.together.BetweenUsRelationshipState.INVITATION_PENDING -> "等待对方加入"
                else -> "与另一个人，分享每天的一次快门"
            }
            LuminousSettingsRow(
                title = "拍摄伙伴",
                subtitle = partnerSubtitle,
                navigationIcon = app.luminous.designsystem.LuminousIcons.ArrowUpRight,
                onClick = onOpenBetweenUs,
            )
            if (togetherState.isPaired) {
                LuminousDivider(subtle = true)
                LuminousSettingsRow(
                    title = "共同摄影提醒",
                    trailing = {
                        LuminousSwitch(
                            checked = togetherState.privacySettings.sharedReminderEnabled,
                            onCheckedChange = { enabled ->
                                scope.launch { togetherCoordinator.toggleSharedReminder(enabled) }
                            },
                        )
                    },
                )
            }
        }

        Spacer(modifier = Modifier.height(34.dp))

        // 04 / ARCHIVE
        LuminousSectionHeader(number = "04", englishTitle = "ARCHIVE", accessibilityTitle = "存档")
        LuminousSettingsRow(
            title = "导出时保存到相册",
            trailing = {
                LuminousSwitch(
                    checked = state.settings.saveToLibrary,
                    onCheckedChange = viewModel::setSaveToLibrary,
                )
            },
        )
        LuminousDivider(subtle = true)
        LuminousSettingsRow(
            title = "存储管理",
            trailingValue = state.storageUsageText,
            onClick = onOpenStorage,
        )

        Spacer(modifier = Modifier.height(34.dp))

        // 05 / INFORMATION
        LuminousSectionHeader(number = "05", englishTitle = "INFORMATION", accessibilityTitle = "信息")
        LuminousSettingsRow(
            title = "隐私与权限",
            onClick = onOpenPrivacy,
        )
        LuminousDivider(subtle = true)
        LuminousSettingsRow(
            title = "关于灵光",
            trailingValue = BuildConfig.VERSION_NAME,
            onClick = onOpenAbout,
        )

        if (BuildConfig.DEBUG) {
            Spacer(modifier = Modifier.height(34.dp))
            // 06 / DEVELOPER
            LuminousSectionHeader(number = "06", englishTitle = "DEVELOPER", accessibilityTitle = "开发者工具")
            LuminousSettingsRow(
                title = "开发者工具",
                trailingValue = "Debug",
                onClick = onOpenDeveloperTools,
            )
        }

        Spacer(modifier = Modifier.height(34.dp))
        Column(
            modifier = Modifier.fillMaxWidth(),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(LuminousSpacing.unit),
        ) {
            Text(
                text = "Luminous.",
                style = LuminousTypography.section.copy(
                    fontSize = androidx.compose.ui.unit.TextUnit(15f, androidx.compose.ui.unit.TextUnitType.Sp),
                    fontWeight = androidx.compose.ui.text.font.FontWeight.Normal,
                ),
                color = colors.ink,
            )
            Text(
                text = "ONE DAY. ONE FRAME.",
                style = LuminousTypography.eyebrow.copy(
                    fontSize = androidx.compose.ui.unit.TextUnit(10f, androidx.compose.ui.unit.TextUnitType.Sp),
                    letterSpacing = androidx.compose.ui.unit.TextUnit(1.4f, androidx.compose.ui.unit.TextUnitType.Sp),
                ),
                color = colors.muted,
            )
        }
        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
    }
}
