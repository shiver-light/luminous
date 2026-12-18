package app.luminous.features.settings

import android.content.Context
import androidx.compose.foundation.background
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
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.luminous.BuildConfig
import app.luminous.core.auth.AuthService
import app.luminous.core.auth.DeviceIdentityStore
import app.luminous.core.auth.SharedPrefsCredentialStorage
import app.luminous.core.network.ApiClient
import app.luminous.core.network.ApiConfiguration
import app.luminous.core.network.ApiEnvironment
import app.luminous.core.pairing.PairingService
import app.luminous.core.pairing.PairingStatusPayload
import app.luminous.designsystem.LuminousDivider
import app.luminous.designsystem.LuminousSectionHeader
import app.luminous.designsystem.LuminousSpacing
import app.luminous.designsystem.LuminousTheme
import app.luminous.designsystem.LuminousTopBar
import app.luminous.designsystem.LuminousTypography
import kotlinx.coroutines.launch

@Composable
fun PairingDebugScreen(onBack: () -> Unit) {
    val context = LocalContext.current
    val prefs = remember { context.getSharedPreferences("luminous_debug_network", Context.MODE_PRIVATE) }
    val environment = remember { ApiEnvironment.fromId(prefs.getString("environment", ApiEnvironment.STAGING.id)) }
    val customLocalUrl = remember { prefs.getString("local_custom_url", defaultLocalUrl()) ?: defaultLocalUrl() }
    val identityStore = remember { DeviceIdentityStore(SharedPrefsCredentialStorage(context)) }
    val client = remember(environment, customLocalUrl) {
        ApiClient(ApiConfiguration(environment = environment, customBaseUrl = customLocalUrl, appVersion = BuildConfig.VERSION_NAME))
    }
    val authService = remember(client) { AuthService(client, identityStore) }
    val pairingService = remember(client) { PairingService(client, identityStore) }
    val scope = rememberCoroutineScope()
    val colors = LuminousTheme.colors

    var session by remember { mutableStateOf(identityStore.loadSession()) }
    var pairing by remember { mutableStateOf<PairingStatusPayload?>(null) }
    var inviteInput by remember { mutableStateOf("") }
    var isBusy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(colors.paper)
            .statusBarsPadding()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = LuminousSpacing.large),
    ) {
        LuminousTopBar(onBack = onBack)
        Spacer(modifier = Modifier.height(LuminousSpacing.small))
        Text(text = "DEVELOPER / PHASE 3", style = LuminousTypography.eyebrow, color = colors.muted)
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(text = "设备身份与双人绑定", style = LuminousTypography.pageTitle, color = colors.ink)
        Spacer(modifier = Modifier.height(LuminousSpacing.unit))
        Text(
            text = "基于 ECDSA P-256 密钥对的匿名认证与双人绑定调试（仅 Debug 可见）。",
            style = LuminousTypography.supporting,
            color = colors.muted,
        )

        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
        LuminousSectionHeader(number = "01", englishTitle = "DEVICE IDENTITY")
        Spacer(modifier = Modifier.height(LuminousSpacing.compact))

        PairingInfoRow("当前环境", "${environment.displayName} (${environment.baseUrl})")
        PairingInfoRow("认证状态", if (session == null) "未注册" else "已认证")
        session?.let { s ->
            PairingInfoRow("User ID", s.userId.take(8) + "…")
            PairingInfoRow("Device ID", s.deviceId.take(8) + "…")
        }

        Spacer(modifier = Modifier.height(12.dp))
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            DebugActionChip(
                text = if (session == null) "匿名注册" else "密钥重认证",
                primary = true,
                enabled = !isBusy,
                modifier = Modifier.weight(1f),
            ) {
                scope.launch {
                    isBusy = true
                    runCatching {
                        if (session == null) authService.registerAnonymous() else authService.authenticateExistingDevice()
                    }.onSuccess {
                        session = it
                        message = "认证成功"
                    }.onFailure { message = it.message }
                    isBusy = false
                }
            }
            if (session != null) {
                DebugActionChip(
                    text = "刷新 Token",
                    primary = false,
                    enabled = !isBusy,
                    modifier = Modifier.weight(1f),
                ) {
                    scope.launch {
                        isBusy = true
                        runCatching { authService.refreshSession() }
                            .onSuccess {
                                session = it
                                message = "Token 刷新成功"
                            }.onFailure { message = it.message }
                        isBusy = false
                    }
                }
                DebugActionChip(
                    text = "退出",
                    primary = false,
                    enabled = !isBusy,
                    modifier = Modifier.weight(0.7f),
                ) {
                    scope.launch {
                        isBusy = true
                        authService.logout()
                        session = null
                        pairing = null
                        message = "已退出会话"
                        isBusy = false
                    }
                }
            }
        }

        if (session != null) {
            Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
            LuminousSectionHeader(number = "02", englishTitle = "TWO-PERSON PAIRING")
            Spacer(modifier = Modifier.height(LuminousSpacing.compact))

            PairingInfoRow("绑定状态", pairing?.status ?: "未查询")
            pairing?.inviteCode?.let { PairingInfoRow("邀请码", it) }
            pairing?.qrPayload?.let { PairingInfoRow("QR Payload", it) }
            pairing?.partnerUserId?.let { PairingInfoRow("伴侣 User ID", it.take(8) + "…") }

            Spacer(modifier = Modifier.height(12.dp))
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                DebugActionChip("查询状态", primary = false, enabled = !isBusy, Modifier.weight(1f)) {
                    scope.launch {
                        isBusy = true
                        runCatching { pairingService.fetchStatus() }
                            .onSuccess {
                                pairing = it
                                message = "绑定状态：${it.status}"
                            }.onFailure { message = it.message }
                        isBusy = false
                    }
                }
                DebugActionChip("生成邀请码", primary = true, enabled = !isBusy, Modifier.weight(1f)) {
                    scope.launch {
                        isBusy = true
                        runCatching { pairingService.createInvite() }
                            .onSuccess {
                                pairing = it
                                message = "邀请码：${it.inviteCode}"
                            }.onFailure { message = it.message }
                        isBusy = false
                    }
                }
            }

            Spacer(modifier = Modifier.height(14.dp))
            LuminousDivider(subtle = true)
            Spacer(modifier = Modifier.height(14.dp))

            OutlinedTextField(
                value = inviteInput,
                onValueChange = { inviteInput = it },
                label = { Text("输入邀请码或 luminous://pair?code=...") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )
            Spacer(modifier = Modifier.height(10.dp))
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                DebugActionChip("加入绑定", primary = true, enabled = !isBusy, Modifier.weight(1f)) {
                    scope.launch {
                        isBusy = true
                        runCatching { pairingService.join(inviteInput) }
                            .onSuccess {
                                pairing = it
                                message = "绑定成功"
                            }.onFailure { message = it.message }
                        isBusy = false
                    }
                }
                DebugActionChip("解除绑定", primary = false, enabled = !isBusy, Modifier.weight(1f)) {
                    scope.launch {
                        isBusy = true
                        runCatching { pairingService.dissolve() }
                            .onSuccess {
                                pairing = it
                                message = "已解除绑定"
                            }.onFailure { message = it.message }
                        isBusy = false
                    }
                }
            }
        }

        message?.let {
            Spacer(modifier = Modifier.height(16.dp))
            Text(text = it, style = LuminousTypography.caption, color = colors.muted)
        }

        Spacer(modifier = Modifier.height(20.dp))
        val pushPerm by app.luminous.core.together.PushNotificationManager.permissionGranted.collectAsState()
        val pushReg by app.luminous.core.together.PushNotificationManager.registrationState.collectAsState()
        val pushLastReg by app.luminous.core.together.PushNotificationManager.lastRegisteredAt.collectAsState()
        val pushLastErr by app.luminous.core.together.PushNotificationManager.lastFailureReason.collectAsState()
        val pushLastEvent by app.luminous.core.together.PushNotificationManager.lastEventType.collectAsState()
        val pushLastEventAt by app.luminous.core.together.PushNotificationManager.lastEventAt.collectAsState()
        val togetherState by app.luminous.app.LuminousAppContainer(context.applicationContext).togetherCoordinator.uiState.collectAsState()
        val timeFormatter = remember { java.text.SimpleDateFormat("HH:mm:ss", java.util.Locale.getDefault()) }

        LuminousSectionHeader(number = "03", englishTitle = "PUSH DIAGNOSTICS")
        Spacer(modifier = Modifier.height(LuminousSpacing.compact))
        PairingInfoRow("Platform / Provider", "android / jpush")
        PairingInfoRow("API Env", app.luminous.BuildConfig.API_ENV)
        PairingInfoRow("JPush AppKey", if (app.luminous.BuildConfig.JPUSH_APP_KEY.isBlank()) "未配置" else "已配置")
        PairingInfoRow("通知权限", if (pushPerm) "已授权" else "未授权")
        PairingInfoRow("共同提醒", if (togetherState.privacySettings.sharedReminderEnabled) "ON" else "OFF")
        PairingInfoRow("Reg ID", app.luminous.core.together.PushNotificationManager.maskedTokenSummary())
        PairingInfoRow("服务端注册", pushReg.summaryText())
        pushLastReg?.let { PairingInfoRow("最近注册", timeFormatter.format(java.util.Date(it))) }
        pushLastErr?.let { PairingInfoRow("最近失败", it) }
        pushLastEvent?.let { PairingInfoRow("最近事件", it) }
        pushLastEventAt?.let { PairingInfoRow("事件时间", timeFormatter.format(java.util.Date(it))) }

        Spacer(modifier = Modifier.height(12.dp))
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            DebugActionChip("重新注册设备", primary = true, enabled = !isBusy, Modifier.weight(1f)) {
                scope.launch {
                    app.luminous.core.together.PushNotificationManager.grantPrivacyAndInit(context)
                    app.luminous.core.together.PushNotificationManager.syncRegistrationIfEnabled(context, force = true)
                }
            }
            DebugActionChip("刷新推送状态", primary = false, enabled = !isBusy, Modifier.weight(1f)) {
                scope.launch {
                    app.luminous.core.together.PushNotificationManager.refreshPermissionStatus(context)
                    app.luminous.core.together.PushNotificationManager.syncRegistrationIfEnabled(context, force = false)
                }
            }
        }
        Spacer(modifier = Modifier.height(LuminousSpacing.extraLarge))
    }
}

@Composable
private fun PairingInfoRow(label: String, value: String) {
    val colors = LuminousTheme.colors
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 3.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Text(text = label, style = LuminousTypography.caption, color = colors.muted)
        Text(text = value, fontFamily = FontFamily.Monospace, fontSize = 12.sp, color = colors.ink)
    }
}

@Composable
private fun DebugActionChip(
    text: String,
    primary: Boolean,
    enabled: Boolean,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    val colors = LuminousTheme.colors
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(8.dp))
            .background(if (primary) colors.forest else colors.pickerTile)
            .clickable(enabled = enabled, onClick = onClick)
            .padding(vertical = 11.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text,
            style = LuminousTypography.caption.copy(fontWeight = FontWeight.Medium),
            color = if (primary) colors.onPrimary else colors.ink,
        )
    }
}
