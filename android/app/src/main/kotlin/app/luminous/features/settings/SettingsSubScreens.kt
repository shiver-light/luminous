package app.luminous.features.settings

import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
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
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.luminous.BuildConfig
import app.luminous.core.storage.DevelopmentMode
import app.luminous.designsystem.LuminousConfirmationDialog
import kotlinx.coroutines.launch
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousSectionHeader
import app.luminous.designsystem.LuminousSettingsRow
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousSwitch
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTopBar
import app.luminous.designsystem.LuminousTypography

@Composable
fun MomentArchiveSettingsScreen(
    viewModel: SettingsViewModel,
    onBack: () -> Unit,
    onOpenPrivacy: () -> Unit,
) {
    val context = LocalContext.current
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val colors = LuminousTheme.colors
    var confirmClearLocation by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        viewModel.refreshPermissions(context)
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
            text = "MOMENT ARCHIVE / 瞬间档案",
            style = LuminousTypography.eyebrow,
            color = colors.muted,
        )
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(
            text = "瞬间档案",
            style = LuminousTypography.pageTitle,
            color = colors.ink,
        )
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(
            text = "记录按下快门那一刻的环境与设备状态。",
            style = LuminousTypography.supporting,
            color = colors.muted,
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        LuminousSectionHeader(number = "01", englishTitle = "CAMERA", accessibilityTitle = "相机与姿态")
        LuminousSettingsRow(
            title = "记录拍摄方向与姿态",
            subtitle = "使用设备传感器记录镜头朝向、仰俯角与横滚姿态（仅采集，不开启后台定位）。",
            trailing = {
                LuminousSwitch(
                    checked = state.settings.recordOrientation,
                    onCheckedChange = viewModel::setRecordOrientation,
                )
            },
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        LuminousSectionHeader(number = "02", englishTitle = "LIGHT & SKY", accessibilityTitle = "光照与天空")
        LuminousSettingsRow(
            title = "记录自然光照",
            subtitle = "有位置权限时本地计算太阳位置与光照时段，无权限时使用本地时间。",
            trailing = {
                LuminousSwitch(
                    checked = state.settings.recordLight,
                    onCheckedChange = viewModel::setRecordLight,
                )
            },
        )
        LuminousDivider(subtle = true)
        LuminousSettingsRow(
            title = "记录月相",
            subtitle = "本地天文算法计算拍摄时的月相与照亮比例。",
            trailing = {
                LuminousSwitch(
                    checked = state.settings.recordLunar,
                    onCheckedChange = viewModel::setRecordLunar,
                )
            },
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        LuminousSectionHeader(number = "03", englishTitle = "LOCATION", accessibilityTitle = "位置")
        LuminousSettingsRow(
            title = "保存精确位置",
            subtitle = "开启后将经纬度保存在本机瞬间档案中；默认关闭。",
            trailing = {
                LuminousSwitch(
                    checked = state.settings.recordLocation,
                    onCheckedChange = viewModel::setRecordLocation,
                )
            },
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        LuminousSectionHeader(number = "04", englishTitle = "MANAGEMENT", accessibilityTitle = "档案管理")
        LuminousSettingsRow(
            title = "位置权限",
            trailingValue = state.locationPermissionStatus,
            onClick = onOpenPrivacy,
        )
        LuminousDivider(subtle = true)
        LuminousSettingsRow(
            title = "清除历史作品中的位置数据",
            subtitle = state.locationClearMessage ?: "仅删除已保存的经纬度与位置记录，不影响照片和快门记录。",
            onClick = { confirmClearLocation = true },
        )
        LuminousDivider(subtle = true)
        LuminousSettingsRow(
            title = "前往系统设置管理定位授权",
            onClick = {
                val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.fromParts("package", context.packageName, null)
                }
                context.startActivity(intent)
            },
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
    }

    if (confirmClearLocation) {
        LuminousConfirmationDialog(
            title = "清除历史位置数据",
            message = "仅删除已保存的位置记录，不会影响照片、每日命题与快门次数。",
            confirmText = "确认清除",
            isDestructive = true,
            onConfirm = {
                confirmClearLocation = false
                viewModel.clearHistoricalLocationData()
            },
            onDismiss = { confirmClearLocation = false },
        )
    }
}

@Composable
fun PrivacyAndPermissionsScreen(
    viewModel: SettingsViewModel,
    onBack: () -> Unit,
) {
    val context = LocalContext.current
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val colors = LuminousTheme.colors

    LaunchedEffect(Unit) {
        viewModel.refreshPermissions(context)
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
            text = "PRIVACY / LUMINOUS",
            style = LuminousTypography.eyebrow,
            color = colors.muted,
        )
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(
            text = "隐私与权限",
            style = LuminousTypography.pageTitle,
            color = colors.ink,
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.large))
        LuminousDivider(subtle = false)

        PrivacyItem(
            title = "个人作品",
            status = "仅本机",
            description = "单人摄影作品默认保存在当前设备的本机目录与数据库中。",
        )
        LuminousDivider(subtle = true)
        PrivacyItem(
            title = "共同摄影",
            status = "按需同步",
            description = "开启共同摄影后，相关照片的加密副本及必要的拍摄信息将通过服务器同步给你的拍摄伙伴，并支持通过极光推送服务发送进度通知。",
        )
        LuminousDivider(subtle = true)
        PrivacyItem(
            title = "相机权限",
            status = state.cameraPermissionStatus,
            description = "用于取景与拍摄。权限拒绝或相机未就绪时不会消耗当天快门。",
        )
        LuminousDivider(subtle = true)
        PrivacyItem(
            title = "相册权限",
            status = "按需请求",
            description = "用于将作品保存到系统相册，不读取已有相册内容。",
        )
        LuminousDivider(subtle = true)
        PrivacyItem(
            title = "通知权限",
            status = state.notificationPermissionStatus,
            description = "用于显影完成提醒及已启用的共同摄影相关通知。",
        )
        LuminousDivider(subtle = true)
        PrivacyItem(
            title = "位置权限",
            status = state.locationPermissionStatus,
            description = "用于你主动开启的光照及位置记录，不申请后台持续定位。默认不保存精确经纬度。",
        )
        LuminousDivider(subtle = true)
        PrivacyItem(
            title = "天气与地理编码",
            status = "纯本地计算",
            description = "Android 版使用本地天文与时间计算自然光照，不上传位置至第三方天气服务。",
        )
        LuminousDivider(subtle = true)
        PrivacyItem(
            title = "信息共享",
            status = "自主管理",
            description = "你可以在拍摄伙伴设置中管理允许共享的信息。",
        )

        LuminousDivider(subtle = false)
        LuminousSettingsRow(
            title = "前往系统设置管理权限",
            onClick = {
                val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.fromParts("package", context.packageName, null)
                }
                context.startActivity(intent)
            },
        )
        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
    }
}

@Composable
private fun PrivacyItem(
    title: String,
    status: String,
    description: String,
) {
    val colors = LuminousTheme.colors
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 14.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(text = title, style = LuminousTypography.control, color = colors.ink)
            Text(text = status, style = LuminousTypography.caption, color = colors.muted)
        }
        Text(text = description, style = LuminousTypography.supporting, color = colors.muted)
    }
}

@Composable
fun AboutLuminousScreen(
    onBack: () -> Unit,
) {
    val colors = LuminousTheme.colors

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.medium),
    ) {
        LuminousTopBar(onBack = onBack)
        Spacer(modifier = Modifier.height(LuminousSpacing.small))

        Text(
            text = "LUMINOUS / ABOUT",
            style = LuminousTypography.eyebrow,
            color = colors.muted,
        )
        Spacer(modifier = Modifier.height(LuminousSpacing.large))

        Text(text = "Luminous.", style = LuminousTypography.brand, color = colors.ink)
        Spacer(modifier = Modifier.height(4.dp))
        Text(text = "灵光摄影", style = LuminousTypography.section, color = colors.ink)
        Spacer(modifier = Modifier.height(4.dp))
        Text(text = "ONE DAY. ONE FRAME.", style = LuminousTypography.eyebrow, color = colors.muted)

        Spacer(modifier = Modifier.height(LuminousSpacing.large))
        LuminousDivider(subtle = false)
        Spacer(modifier = Modifier.height(LuminousSpacing.large))

        Text(
            text = "每天一次快门，\n留下属于今天的瞬间。",
            style = LuminousTypography.prompt,
            color = colors.ink,
        )
        Spacer(modifier = Modifier.height(LuminousSpacing.medium))
        Text(
            text = "每天随机获得一个摄影命题，每个自然日只有一次有效快门机会。拍下的照片进入个人摄影日历，成为时间里的一首无字诗。",
            style = LuminousTypography.supporting,
            color = colors.muted,
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.large))
        LuminousDivider(subtle = true)
        LuminousSettingsRow(
            title = "版本",
            trailingValue = "Version ${BuildConfig.VERSION_NAME} (Build ${BuildConfig.VERSION_CODE})",
        )
        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
    }
}

@Composable
fun ProfileSettingsScreen(
    togetherCoordinator: app.luminous.core.together.TogetherCoordinator?,
    onBack: () -> Unit,
) {
    val colors = LuminousTheme.colors
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    val togetherState = togetherCoordinator?.uiState?.collectAsStateWithLifecycle()?.value
    val userProfile = togetherState?.userProfile ?: app.luminous.core.auth.UserProfile()
    var showNicknameSheet by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf(false) }
    var showBirthdaySheet by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf(false) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.medium),
    ) {
        LuminousTopBar(onBack = onBack)
        Spacer(modifier = Modifier.height(LuminousSpacing.small))
        Text(text = "PROFILE / LUMINOUS", style = LuminousTypography.eyebrow, color = colors.muted)
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(text = "个人资料", style = LuminousTypography.pageTitle, color = colors.ink)
        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        LuminousSectionHeader(number = "01", englishTitle = "IDENTITY", accessibilityTitle = "个人身份")
        LuminousSettingsRow(
            title = "昵称",
            trailingValue = app.luminous.core.auth.DisplayNameResolver.profileDisplayName(userProfile.nickname),
            trailingValueIsSecondary = app.luminous.core.auth.DisplayNameResolver.sanitizeNickname(userProfile.nickname) == null,
            onClick = { showNicknameSheet = true },
        )
        LuminousDivider(subtle = true)
        LuminousSettingsRow(
            title = "生日",
            trailingValue = app.luminous.core.auth.DisplayNameResolver.formatNumericBirthday(
                userProfile.birthdayMonth,
                userProfile.birthdayDay,
                userProfile.birthdayYear,
            ),
            trailingValueIsSecondary = !userProfile.hasBirthday,
            onClick = { showBirthdaySheet = true },
        )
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
}

@Composable
fun DevelopmentSettingsScreen(
    viewModel: SettingsViewModel,
    onBack: () -> Unit,
    onOpenSeasonalDevelopment: () -> Unit,
) {
    val context = LocalContext.current
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val colors = LuminousTheme.colors
    val isDelayed = state.settings.developmentMode == DevelopmentMode.DELAYED

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.medium),
    ) {
        LuminousTopBar(onBack = onBack)
        Spacer(modifier = Modifier.height(LuminousSpacing.small))
        Text(text = "DEVELOPMENT / LUMINOUS", style = LuminousTypography.eyebrow, color = colors.muted)
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(text = "显影", style = LuminousTypography.pageTitle, color = colors.ink)
        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        LuminousSectionHeader(number = "01", englishTitle = "REVEAL", accessibilityTitle = "显影方式")
        app.luminous.designsystem.LuminousSelectionRow(
            title = "即时显影",
            selected = !isDelayed,
            onClick = { viewModel.selectDevelopmentMode(DevelopmentMode.INSTANT) },
        )
        LuminousDivider(subtle = true)
        app.luminous.designsystem.LuminousSelectionRow(
            title = "延迟显影",
            selected = isDelayed,
            onClick = { viewModel.selectDevelopmentMode(DevelopmentMode.DELAYED) },
        )
        if (isDelayed) {
            LuminousDivider(subtle = true)
            val timeFormatted = String.format("%02d:%02d", state.settings.revealHour, state.settings.revealMinute)
            LuminousSettingsRow(
                title = "显影时间",
                subtitle = "晚于设定时间拍摄的作品将立即显影。",
                trailingValue = timeFormatted,
                onClick = {
                    android.app.TimePickerDialog(
                        context,
                        { _, hour, minute -> viewModel.setRevealTime(hour, minute) },
                        state.settings.revealHour,
                        state.settings.revealMinute,
                        true,
                    ).show()
                },
            )
        }

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        LuminousSectionHeader(number = "02", englishTitle = "FILM DEVELOPMENT", accessibilityTitle = "胶片显影")
        LuminousSettingsRow(
            title = "季节显影",
            trailingValue = state.settings.seasonalDevelopmentMode.titleZh,
            onClick = onOpenSeasonalDevelopment,
        )
    }
}

@Composable
fun PaperSettingsScreen(
    viewModel: SettingsViewModel,
    onBack: () -> Unit,
) {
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
        Text(text = "FILM & PAPER", style = LuminousTypography.eyebrow, color = colors.muted)
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(text = "胶片与相纸", style = LuminousTypography.pageTitle, color = colors.ink)
        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        LuminousSectionHeader(number = "01", englishTitle = "AUTO PAPER", accessibilityTitle = "自动相纸")
        LuminousSettingsRow(
            title = "自动添加相纸",
            subtitle = "为没有原生相纸的胶片保留一圈留白。",
            trailing = {
                LuminousSwitch(
                    checked = state.settings.autoPaperEnabled,
                    onCheckedChange = viewModel::setAutoPaperEnabled,
                )
            },
        )
        if (state.settings.autoPaperEnabled) {
            Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
            LuminousSectionHeader(number = "02", englishTitle = "TEMPLATE", accessibilityTitle = "相纸模板")
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(vertical = 8.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                verticalAlignment = Alignment.Top,
            ) {
                app.luminous.core.imaging.AutoPaperTemplateId.entries.forEach { tpl ->
                    val isSelected = state.settings.autoPaperTemplateId == tpl.id
                    val zhName = when (tpl) {
                        app.luminous.core.imaging.AutoPaperTemplateId.CLASSIC -> "经典"
                        app.luminous.core.imaging.AutoPaperTemplateId.MINIMAL -> "极简"
                        app.luminous.core.imaging.AutoPaperTemplateId.GALLERY -> "画廊"
                    }
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .clickable { viewModel.setAutoPaperTemplateId(tpl.id) },
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        AutoPaperMiniPreviewCard(template = tpl, isSelected = isSelected)
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Text(
                                text = tpl.title,
                                style = LuminousTypography.supporting,
                                color = colors.ink,
                            )
                            Text(
                                text = zhName,
                                style = LuminousTypography.caption,
                                color = colors.muted,
                            )
                        }
                    }
                }
            }
        }
        Spacer(modifier = Modifier.height(LuminousSpacing.medium))
        Text(
            text = "拍立得与半格摄影保留原生相纸。\n已拍摄的作品不受影响。",
            style = LuminousTypography.caption,
            color = colors.muted,
        )
    }
}

@Composable
private fun AutoPaperMiniPreviewCard(
    template: app.luminous.core.imaging.AutoPaperTemplateId,
    isSelected: Boolean,
) {
    val colors = LuminousTheme.colors
    val topRatio: Float
    val sideRatio: Float
    val bottomRatio: Float
    val paperColor: Color
    when (template) {
        app.luminous.core.imaging.AutoPaperTemplateId.CLASSIC -> {
            topRatio = 0.04f
            sideRatio = 0.04f
            bottomRatio = 0.14f
            paperColor = Color(0xFFF7F4ED)
        }
        app.luminous.core.imaging.AutoPaperTemplateId.MINIMAL -> {
            topRatio = 0.025f
            sideRatio = 0.025f
            bottomRatio = 0.025f
            paperColor = Color(0xFFF9F8F3)
        }
        app.luminous.core.imaging.AutoPaperTemplateId.GALLERY -> {
            topRatio = 0.08f
            sideRatio = 0.08f
            bottomRatio = 0.10f
            paperColor = Color(0xFFFAF9F5)
        }
    }
    val baseEdge = 76f
    val topPad = maxOf(2f, baseEdge * topRatio * 1.45f).dp
    val sidePad = maxOf(2f, baseEdge * sideRatio * 1.45f).dp
    val bottomPad = maxOf(2f, baseEdge * bottomRatio * 1.45f).dp

    Box(
        modifier = Modifier.height(106.dp),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            modifier = Modifier
                .background(paperColor)
                .border(
                    width = if (isSelected) 1.5.dp else 0.6.dp,
                    color = if (isSelected) colors.forest else colors.divider.copy(alpha = 0.75f),
                )
                .padding(start = sidePad, end = sidePad, top = topPad, bottom = bottomPad),
        ) {
            Box(
                modifier = Modifier
                    .size(62.dp)
                    .background(
                        Brush.verticalGradient(
                            colors = listOf(
                                Color(0xFFB8C4BA),
                                Color(0xFFD9D1BF),
                                Color(0xFF70806E),
                            ),
                        ),
                    ),
            )
        }
    }
}

@Composable
fun StorageSettingsScreen(
    viewModel: SettingsViewModel,
    onBack: () -> Unit,
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val colors = LuminousTheme.colors
    var confirmClearCache by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf(false) }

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
        Text(text = "STORAGE / LUMINOUS", style = LuminousTypography.eyebrow, color = colors.muted)
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(text = "存储管理", style = LuminousTypography.pageTitle, color = colors.ink)
        Spacer(modifier = Modifier.height(LuminousSpacing.large))

        Text(
            text = state.storageUsageText,
            style = LuminousTypography.pageTitle,
            color = colors.ink,
        )
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(
            text = "已使用本机空间",
            style = LuminousTypography.supporting,
            color = colors.muted,
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        LuminousSectionHeader(number = "01", englishTitle = "CACHE", accessibilityTitle = "缓存清理")
        val cacheBytes = state.exportCacheBytes
        val cacheLabel = if (cacheBytes <= 0L) {
            "无需清理"
        } else {
            android.text.format.Formatter.formatShortFileSize(androidx.compose.ui.platform.LocalContext.current, cacheBytes)
        }
        LuminousSettingsRow(
            title = "导出缓存",
            trailingValue = cacheLabel,
        )
        LuminousDivider(subtle = true)
        LuminousSettingsRow(
            title = "清理导出缓存",
            subtitle = if (cacheBytes <= 0L) "当前没有可清理的导出缓存。" else (state.cacheStatusMessage ?: "清理缓存不会删除已保存的作品。"),
            onClick = if (cacheBytes > 0L) ({ confirmClearCache = true }) else null,
        )
    }

    if (confirmClearCache) {
        app.luminous.designsystem.LuminousConfirmationDialog(
            title = "清理导出缓存",
            message = "清理缓存不会删除已保存的作品、原始照片或快门记录。",
            confirmText = "清理",
            onConfirm = {
                confirmClearCache = false
                viewModel.clearExportCache()
            },
            onDismiss = { confirmClearCache = false },
        )
    }
}

@Composable
fun DeveloperToolsScreen(
    onBack: () -> Unit,
    onOpenServerConnection: () -> Unit,
    onOpenPairingDebug: () -> Unit,
) {
    val colors = LuminousTheme.colors

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = LuminousSpacing.large, vertical = LuminousSpacing.medium),
    ) {
        LuminousTopBar(onBack = onBack)
        Spacer(modifier = Modifier.height(LuminousSpacing.small))
        Text(text = "DEVELOPER / DEBUG", style = LuminousTypography.eyebrow, color = colors.muted)
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(text = "开发者工具", style = LuminousTypography.pageTitle, color = colors.ink)
        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        LuminousSectionHeader(number = "02", englishTitle = "NETWORK", accessibilityTitle = "网络与服务器")
        LuminousSettingsRow(title = "服务器连接", onClick = onOpenServerConnection)

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

        LuminousSectionHeader(number = "03", englishTitle = "TOGETHER", accessibilityTitle = "双人调试")
        LuminousSettingsRow(title = "设备身份与双人绑定", onClick = onOpenPairingDebug)
    }
}
