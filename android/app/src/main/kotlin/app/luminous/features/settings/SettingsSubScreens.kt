package app.luminous.features.settings

import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.luminous.BuildConfig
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
            text = "记录按下快门的那一刻：\n方向、光照、天气与天空的状态。",
            style = LuminousTypography.supporting,
            color = colors.muted,
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))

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
        LuminousDivider(subtle = true)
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
        LuminousDivider(subtle = true)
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

        LuminousSectionHeader(number = "PRIVACY", englishTitle = "权限与隐私")
        LuminousSettingsRow(
            title = "位置权限",
            subtitle = state.locationPermissionStatus,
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
            text = "你的照片，\n只属于你。",
            style = LuminousTypography.pageTitle,
            color = colors.ink,
        )
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(
            text = "作品与命题仅保存在本机。",
            style = LuminousTypography.supporting,
            color = colors.muted,
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.large))
        LuminousDivider(subtle = false)

        PrivacyItem(
            title = "本地存储",
            status = "仅本机",
            description = "照片原图、缩略图与每日命题均保存在当前设备的本机目录与 Room 数据库中。V1 不包含账号系统或云端上传。",
        )
        LuminousDivider(subtle = true)
        PrivacyItem(
            title = "相机权限",
            status = state.cameraPermissionStatus,
            description = "仅用于每天一次的取景与拍摄。权限拒绝或相机未就绪时不会消耗当天快门。",
        )
        LuminousDivider(subtle = true)
        PrivacyItem(
            title = "通知权限",
            status = state.notificationPermissionStatus,
            description = "仅在开启「延迟显影」与「显影完成提醒」时，用于在本地安排当天的显影到达通知。",
        )
        LuminousDivider(subtle = true)
        PrivacyItem(
            title = "位置权限",
            status = state.locationPermissionStatus,
            description = "仅在您主动开启自然光照或位置记录后使用期间定位，不申请后台持续定位。默认不保存精确经纬度。",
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
            trailingValue = "Version ${BuildConfig.VERSION_NAME}",
        )
        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
    }
}
