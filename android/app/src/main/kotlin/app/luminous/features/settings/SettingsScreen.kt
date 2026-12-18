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
    onOpenAppearance: () -> Unit = {},
    onOpenInspirationMode: () -> Unit = {},
    onOpenBetweenUs: () -> Unit = {},
    onOpenSharedPrivacy: () -> Unit = {},
    onOpenSeasonalDevelopment: () -> Unit = {},
    onOpenMomentArchiveSettings: () -> Unit = {},
    onOpenPrivacy: () -> Unit = {},
    onOpenAbout: () -> Unit = {},
    onOpenServerConnection: () -> Unit = {},
    onOpenPairingDebug: () -> Unit = {},
) {
    val context = LocalContext.current
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val colors = LuminousTheme.colors
    var confirmClearCache by remember { mutableStateOf(false) }
    var showNicknameSheet by remember { mutableStateOf(false) }
    var showBirthdaySheet by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val togetherState = togetherCoordinator?.uiState?.collectAsStateWithLifecycle()?.value
    val userProfile = togetherState?.userProfile ?: app.luminous.core.auth.UserProfile()
    val prologueEnabled = prologueCoordinator?.isEnabled?.collectAsStateWithLifecycle()?.value ?: true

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

        if (togetherCoordinator != null) {
            LuminousSectionHeader(number = "00", englishTitle = "PROFILE")
            LuminousSettingsRow(
                title = "昵称",
                trailingValue = app.luminous.core.auth.DisplayNameResolver.profileDisplayName(userProfile.nickname),
                onClick = { showNicknameSheet = true },
            )
            LuminousDivider()
            LuminousSettingsRow(
                title = "生日",
                trailingValue = app.luminous.core.auth.DisplayNameResolver.formatNumericBirthday(
                    userProfile.birthdayMonth,
                    userProfile.birthdayDay,
                    userProfile.birthdayYear,
                ),
                onClick = { showBirthdaySheet = true },
            )
            Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
        }

        if (showNicknameSheet && togetherCoordinator != null) {
            NicknameEditorSheet(
                initialNickname = userProfile.nickname,
                onDismiss = { showNicknameSheet = false },
                onSave = { newNick ->
                    scope.launch {
                        togetherCoordinator.updateProfile(
                            nickname = newNick,
                            birthdayYear = userProfile.birthdayYear,
                            birthdayMonth = userProfile.birthdayMonth,
                            birthdayDay = userProfile.birthdayDay,
                            shareBirthday = userProfile.shareBirthday,
                        )
                    }
                },
            )
        }

        if (showBirthdaySheet && togetherCoordinator != null) {
            BirthdayPickerSheet(
                initialYear = userProfile.birthdayYear,
                initialMonth = userProfile.birthdayMonth,
                initialDay = userProfile.birthdayDay,
                initialShare = userProfile.shareBirthday,
                isPaired = togetherState?.isPaired == true,
                onDismiss = { showBirthdaySheet = false },
                onSave = { year, month, day, share ->
                    scope.launch {
                        togetherCoordinator.updateProfile(
                            nickname = userProfile.nickname,
                            birthdayYear = year,
                            birthdayMonth = month,
                            birthdayDay = day,
                            shareBirthday = share,
                        )
                    }
                },
            )
        }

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
        LuminousSettingsRow(
            title = "灵感模式",
            subtitle = "今日实际生效：${state.todayMode.title} · 次日生效",
            trailingValue = state.settings.inspirationMode.title,
            onClick = onOpenInspirationMode,
        )

        if (togetherCoordinator != null) {
            val togetherState by togetherCoordinator.uiState.collectAsStateWithLifecycle()
            val scope = rememberCoroutineScope()
            Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
            LuminousSectionHeader(number = "02", englishTitle = "BETWEEN US")
            LuminousSettingsRow(
                title = "拍摄伙伴",
                subtitle = if (togetherState.isPaired) "彼此共同摄影已连接" else "想和你一起记录世界",
                trailingValue = if (togetherState.isPaired) togetherState.partnerDisplayInitial else "未连接",
                onClick = onOpenBetweenUs,
            )
            if (togetherState.isPaired) {
                LuminousDivider()
                LuminousSettingsRow(
                    title = "共同摄影提醒",
                    subtitle = "对方完成拍摄或作品显影时提醒",
                    trailing = {
                        LuminousSwitch(
                            checked = togetherState.privacySettings.sharedReminderEnabled,
                            onCheckedChange = { enabled ->
                                scope.launch { togetherCoordinator.toggleSharedReminder(enabled) }
                            },
                        )
                    },
                )
                LuminousDivider()
                LuminousSettingsRow(
                    title = "共享信息",
                    subtitle = "仅同步必要作品信息",
                    onClick = onOpenSharedPrivacy,
                )
            }
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        // 03 / DEVELOPMENT
        LuminousSectionHeader(number = "03", englishTitle = "DEVELOPMENT")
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

        LuminousDivider(subtle = true)
        LuminousSettingsRow(
            title = "季节显影",
            trailingValue = state.settings.seasonalDevelopmentMode.titleZh,
            onClick = onOpenSeasonalDevelopment,
        )
        if (prologueCoordinator != null) {
            LuminousDivider(subtle = true)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 52.dp)
                    .padding(vertical = LuminousSpacing.unit),
                verticalAlignment = androidx.compose.ui.Alignment.CenterVertically,
            ) {
                Text(
                    text = "序言",
                    style = LuminousTypography.supporting,
                    color = colors.ink,
                    modifier = Modifier
                        .weight(1f)
                        .clickable { prologueCoordinator.presentPreview() }
                        .padding(vertical = 4.dp),
                )
                LuminousSwitch(
                    checked = prologueEnabled,
                    onCheckedChange = { prologueCoordinator.setEnabled(it) },
                )
            }
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        // 03 / CAMERA
        LuminousSectionHeader(number = "03", englishTitle = "CAMERA")
        LuminousSettingsRow(
            title = "快门前提醒",
            subtitle = "按下快门后，当天不能再次拍摄。",
            trailing = {
                LuminousSwitch(
                    checked = state.settings.shutterWarning,
                    onCheckedChange = viewModel::setShutterWarning,
                )
            },
        )
        LuminousDivider(subtle = true)
        LuminousSettingsRow(
            title = "瞬间档案",
            subtitle = "方向、光照、天气与位置记录",
            onClick = onOpenMomentArchiveSettings,
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        // 04 / PAPER
        LuminousSectionHeader(number = "04", englishTitle = "PAPER")
        LuminousSettingsRow(
            title = "为无相纸胶片添加相纸",
            subtitle = "仅对原色、黑白、暖调等无原生相纸的胶片生效，拍立得与半格相纸保持不变。",
            trailing = {
                LuminousSwitch(
                    checked = state.settings.autoPaperEnabled,
                    onCheckedChange = viewModel::setAutoPaperEnabled,
                )
            },
        )
        if (state.settings.autoPaperEnabled) {
            LuminousDivider(subtle = true)
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(vertical = 8.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text(
                    text = "相纸模板",
                    style = LuminousTypography.supporting,
                    color = colors.ink,
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    app.luminous.core.imaging.AutoPaperTemplateId.entries.forEach { tpl ->
                        val isSelected = state.settings.autoPaperTemplateId == tpl.id
                        Surface(
                            shape = RoundedCornerShape(8.dp),
                            color = if (isSelected) colors.forest else colors.surface,
                            modifier = Modifier
                                .weight(1f)
                                .clickable { viewModel.setAutoPaperTemplateId(tpl.id) },
                        ) {
                            Column(
                                modifier = Modifier.padding(vertical = 8.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                            ) {
                                Text(
                                    text = tpl.title,
                                    style = LuminousTypography.supporting,
                                    color = if (isSelected) colors.paper else colors.ink,
                                )
                                Text(
                                    text = tpl.subtitle,
                                    style = LuminousTypography.caption,
                                    color = if (isSelected) colors.paper else colors.muted,
                                )
                            }
                        }
                    }
                }
            }
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        // 05 / PHOTO & STORAGE
        LuminousSectionHeader(number = "05", englishTitle = "PHOTO & STORAGE")
        LuminousSettingsRow(
            title = "导出时保存到系统相册",
            trailing = {
                LuminousSwitch(
                    checked = state.settings.saveToLibrary,
                    onCheckedChange = viewModel::setSaveToLibrary,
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
            title = "清理导出缓存",
            subtitle = state.cacheStatusMessage ?: "仅清理分享导出的临时副本",
            onClick = {
                if (state.exportCacheBytes == 0L) {
                    viewModel.clearExportCache()
                } else {
                    confirmClearCache = true
                }
            },
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        // 05 / INFORMATION
        LuminousSectionHeader(number = "05", englishTitle = "INFORMATION")
        LuminousSettingsRow(
            title = "隐私与权限",
            onClick = onOpenPrivacy,
        )
        LuminousDivider(subtle = true)
        LuminousSettingsRow(
            title = "关于灵光摄影",
            onClick = onOpenAbout,
        )

        if (BuildConfig.DEBUG) {
            Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
            LuminousSectionHeader(number = "DEBUG", englishTitle = "DEVELOPER")
            LuminousSettingsRow(
                title = "服务器连接",
                subtitle = "开发者选项 · Local / Cloudflare Tunnel 连通性测试（仅 Debug 可见）",
                onClick = onOpenServerConnection,
            )
            LuminousDivider(subtle = true)
            LuminousSettingsRow(
                title = "设备身份与双人绑定",
                subtitle = "Phase 3 · 匿名设备认证、邀请码与二维码绑定调试（仅 Debug 可见）",
                onClick = onOpenPairingDebug,
            )
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
        LuminousDivider(subtle = true)
        Spacer(modifier = Modifier.height(LuminousSpacing.compact))
        Text(
            text = "ONE DAY. ONE FRAME.",
            style = LuminousTypography.eyebrow,
            color = colors.muted,
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
    }

    if (confirmClearCache) {
        LuminousConfirmationDialog(
            title = "清理导出缓存",
            message = "仅删除临时导出缓存，不会删除原始作品、缩略图、每日记录或快门状态。",
            confirmText = "清理",
            onConfirm = {
                confirmClearCache = false
                viewModel.clearExportCache()
            },
            onDismiss = { confirmClearCache = false },
        )
    }
}
