package app.luminous.features.together

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.luminous.core.pairing.PairingService
import app.luminous.core.pairing.PairingStatusPayload
import app.luminous.core.together.BetweenUsRelationshipState
import app.luminous.core.together.TogetherCaptureMode
import app.luminous.core.together.TogetherCoordinator
import app.luminous.core.together.TogetherPrivacySettings
import app.luminous.core.together.TogetherSelectionMode
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BetweenUsRouteScreen(
    coordinator: TogetherCoordinator,
    onBack: () -> Unit,
    onOpenSharedPrivacy: () -> Unit,
) {
    val state by coordinator.uiState.collectAsState()
    val scope = rememberCoroutineScope()
    var showAcceptDialog by remember { mutableStateOf(false) }
    var showScanner by remember { mutableStateOf(false) }
    var showSuccess by remember { mutableStateOf(false) }
    var inviteCodeInput by remember { mutableStateOf("") }
    var pendingConfirmCode by remember { mutableStateOf<String?>(null) }
    var showUnpairConfirm by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        if (state.relationshipState == BetweenUsRelationshipState.UNREGISTERED) {
            coordinator.enableBetweenUsAndRefresh()
        } else {
            coordinator.refreshOnForeground()
        }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("彼此", fontFamily = FontFamily.Serif) },
                navigationIcon = {
                    TextButton(onClick = onBack, modifier = Modifier.defaultMinSize(minHeight = 48.dp)) {
                        Text("返回")
                    }
                },
            )
        },
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp, vertical = 28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(24.dp),
        ) {
            when {
                showSuccess && state.isPaired -> {
                    PairingSuccessContent(
                        partnerInitial = state.partnerDisplayInitial,
                        myName = state.displayName,
                        pairedAt = state.pairingStatus?.pairedAt,
                        onDone = { showSuccess = false },
                    )
                }
                state.isPaired -> {
                    PartnerDetailContent(
                        myName = state.displayName,
                        partnerInitial = state.partnerDisplayInitial,
                        pairedAt = state.pairingStatus?.pairedAt,
                        artworkCount = state.sharedArtworks.size,
                        currentPrompt = state.currentSession?.promptTitle,
                        selectedMode = state.selectedMode,
                        selectionMode = state.selectionMode,
                        availableSelectionModes = coordinator.availableSelectionModes(),
                        togetherSession = state.togetherSession,
                        eligibilityLabel = coordinator.eligibilityBanner(localEligible = true).label,
                        cadenceMode = state.cadenceState?.cadenceMode ?: "occasional",
                        isBusy = state.isBusy,
                        errorMessage = state.errorMessage,
                        onSelectMode = { coordinator.selectMode(it) },
                        onSelectSelectionMode = { coordinator.selectSelectionMode(it) },
                        onStartToday = { scope.launch { coordinator.startOrJoinTogetherSession(localEligible = true) } },
                        onSubmitChoice = { cid -> scope.launch { coordinator.submitTogetherChoice(cid) } },
                        onCancelSession = { scope.launch { coordinator.cancelTogetherSession() } },
                        onOpenSharedPrivacy = onOpenSharedPrivacy,
                        onRequestUnpair = { showUnpairConfirm = true },
                    )
                }
                state.relationshipState == BetweenUsRelationshipState.INVITATION_PENDING &&
                    !state.pairingStatus?.inviteCode.isNullOrBlank() -> {
                    CreateInvitationContent(
                        invite = state.pairingStatus!!,
                        onCancel = { scope.launch { coordinator.dissolvePairing() } },
                    )
                }
                else -> {
                    UnboundContent(
                        isBusy = state.isBusy,
                        errorMessage = state.errorMessage,
                        onCreateInvitation = { scope.launch { coordinator.createInvitation() } },
                        onOpenAccept = { showAcceptDialog = true },
                    )
                }
            }
        }
    }

    if (showAcceptDialog) {
        val context = LocalContext.current
        AlertDialog(
            onDismissRequest = { showAcceptDialog = false },
            title = { Text("接受邀请", fontFamily = FontFamily.Serif) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    OutlinedTextField(
                        value = inviteCodeInput,
                        onValueChange = { inviteCodeInput = it.uppercase() },
                        label = { Text("8 位邀请码") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        OutlinedButton(onClick = {
                            val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                            val clip = cm?.primaryClip?.getItemAt(0)?.text?.toString().orEmpty()
                            inviteCodeInput = PairingService.parseInviteCode(clip) ?: clip
                        }) { Text("粘贴") }
                        OutlinedButton(onClick = { showScanner = true }) { Text("扫描二维码") }
                    }
                    state.errorMessage?.let { Text(it, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant) }
                }
            },
            confirmButton = {
                val parsed = PairingService.parseInviteCode(inviteCodeInput)
                Button(
                    enabled = parsed != null && !state.isBusy,
                    onClick = { pendingConfirmCode = parsed },
                ) { Text("确认加入") }
            },
            dismissButton = {
                TextButton(onClick = { showAcceptDialog = false }) { Text("关闭") }
            },
        )
    }

    if (showScanner) {
        QrScannerDialog(
            onCodeScanned = { code ->
                inviteCodeInput = code
                pendingConfirmCode = code
            },
            onDismiss = { showScanner = false },
        )
    }

    pendingConfirmCode?.let { code ->
        AlertDialog(
            onDismissRequest = { pendingConfirmCode = null },
            title = { Text("确认绑定拍摄伙伴？") },
            text = { Text("确认与对方建立彼此拍摄关系。每天依然共享唯一一次快门机会。") },
            confirmButton = {
                Button(onClick = {
                    pendingConfirmCode = null
                    scope.launch {
                        val ok = coordinator.acceptInvitation(code)
                        if (ok) {
                            showAcceptDialog = false
                            showSuccess = true
                        }
                    }
                }) { Text("接受") }
            },
            dismissButton = {
                TextButton(onClick = { pendingConfirmCode = null }) { Text("取消") }
            },
        )
    }

    if (showUnpairConfirm) {
        AlertDialog(
            onDismissRequest = { showUnpairConfirm = false },
            title = { Text("解除绑定") },
            text = { Text("解除后无法继续共同拍摄；个人摄影作品保持不变，已保存的共同作品将保留，且不会重置今日快门。") },
            confirmButton = {
                Button(onClick = {
                    showUnpairConfirm = false
                    scope.launch { coordinator.dissolvePairing() }
                }) { Text("确认解除绑定") }
            },
            dismissButton = {
                TextButton(onClick = { showUnpairConfirm = false }) { Text("保留原样") }
            },
        )
    }
}

@Composable
private fun UnboundContent(
    isBusy: Boolean,
    errorMessage: String?,
    onCreateInvitation: () -> Unit,
    onOpenAccept: () -> Unit,
) {
    Text("BETWEEN US", fontSize = 11.sp, letterSpacing = 3.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    InterlockingCirclesGlyph(width = 88.dp)
    Text("想和你一起记录世界。", fontSize = 24.sp, fontFamily = FontFamily.Serif, textAlign = TextAlign.Center)
    Text("一天，两次快门，一张共同的照片。", fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
    if (!errorMessage.isNullOrBlank()) {
        Text(errorMessage, fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
    }
    Button(
        onClick = onCreateInvitation,
        enabled = !isBusy,
        modifier = Modifier.fillMaxWidth().defaultMinSize(minHeight = 48.dp),
    ) {
        Text(if (isBusy) "正在创建邀请..." else "创建邀请")
    }
    TextButton(onClick = onOpenAccept, modifier = Modifier.fillMaxWidth().defaultMinSize(minHeight = 48.dp)) {
        Text("接受邀请", color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun CreateInvitationContent(
    invite: PairingStatusPayload,
    onCancel: () -> Unit,
) {
    val context = LocalContext.current
    var copied by remember { mutableStateOf(false) }
    val code = invite.inviteCode.orEmpty()
    val qr = invite.qrPayload?.takeIf { it.isNotBlank() } ?: "luminous://pair?code=$code"
    val formatted = formatInviteCode(code)

    Text("BETWEEN US", fontSize = 11.sp, letterSpacing = 3.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    Text("An Invitation", fontSize = 13.sp, fontFamily = FontFamily.Serif, color = MaterialTheme.colorScheme.onSurfaceVariant)
    LocalQrCodeImage(payload = qr)
    Text(formatted, fontSize = 24.sp, fontFamily = FontFamily.Monospace, letterSpacing = 2.sp)
    Text("有效期至 ${invite.expiresAt.orEmpty()}", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)

    Button(
        onClick = {
            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, "想和你一起记录世界。\n邀请码：$code\n\nBETWEEN US\nLuminous")
            }
            context.startActivity(Intent.createChooser(sendIntent, "分享邀请"))
        },
        modifier = Modifier.fillMaxWidth().defaultMinSize(minHeight = 48.dp),
    ) { Text("分享邀请") }

    OutlinedButton(
        onClick = {
            val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
            cm?.setPrimaryClip(ClipData.newPlainText("inviteCode", code))
            copied = true
        },
        modifier = Modifier.fillMaxWidth().defaultMinSize(minHeight = 48.dp),
    ) { Text(if (copied) "已复制邀请码" else "复制邀请码") }

    TextButton(onClick = onCancel, modifier = Modifier.defaultMinSize(minHeight = 48.dp)) {
        Text("取消邀请", color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun PairingSuccessContent(
    partnerInitial: String,
    myName: String,
    pairedAt: String?,
    onDone: () -> Unit,
) {
    Text("BETWEEN US", fontSize = 11.sp, letterSpacing = 3.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
        Text(partnerInitial, fontSize = 14.sp, fontFamily = FontFamily.Serif)
        InterlockingCirclesGlyph(width = 92.dp, animateOverlap = true)
        Text(myName, fontSize = 14.sp, fontFamily = FontFamily.Serif)
    }
    if (!pairedAt.isNullOrBlank()) {
        Text(pairedAt.take(10), fontSize = 12.sp, fontFamily = FontFamily.Serif, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
    Text("从今天开始，一起看。", fontSize = 22.sp, fontFamily = FontFamily.Serif)
    Text("开始今日摄影 / 明天开始", fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    Button(onClick = onDone, modifier = Modifier.defaultMinSize(minHeight = 48.dp)) { Text("完成") }
}

@Composable
private fun PartnerDetailContent(
    myName: String,
    partnerInitial: String,
    pairedAt: String?,
    artworkCount: Int,
    currentPrompt: String?,
    selectedMode: TogetherCaptureMode,
    selectionMode: TogetherSelectionMode,
    availableSelectionModes: List<TogetherSelectionMode>,
    togetherSession: app.luminous.core.session.TogetherSessionPayload?,
    eligibilityLabel: String,
    cadenceMode: String,
    isBusy: Boolean,
    errorMessage: String?,
    onSelectMode: (TogetherCaptureMode) -> Unit,
    onSelectSelectionMode: (TogetherSelectionMode) -> Unit,
    onStartToday: () -> Unit,
    onSubmitChoice: (String) -> Unit,
    onCancelSession: () -> Unit,
    onOpenSharedPrivacy: () -> Unit,
    onRequestUnpair: () -> Unit,
) {
    Text("BETWEEN US", fontSize = 11.sp, letterSpacing = 3.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    InterlockingCirclesGlyph(width = 88.dp)
    Text("$myName  ·  $partnerInitial", fontSize = 20.sp, fontFamily = FontFamily.Serif)
    if (!pairedAt.isNullOrBlank()) {
        Text("绑定于 ${pairedAt.take(10)}", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
    HorizontalDivider()
    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Text("共同作品")
        Text("$artworkCount 幅", color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
    if (!currentPrompt.isNullOrBlank()) {
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text("今日共同命题")
            Text(currentPrompt, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
    HorizontalDivider()
    Text("共同摄影设置", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        TogetherCaptureMode.entries.forEach { mode ->
            if (mode == selectedMode) {
                Button(onClick = { onSelectMode(mode) }, modifier = Modifier.weight(1f)) { Text(mode.title) }
            } else {
                OutlinedButton(onClick = { onSelectMode(mode) }, modifier = Modifier.weight(1f)) { Text(mode.title) }
            }
        }
    }
    Column(verticalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.fillMaxWidth()) {
        availableSelectionModes.forEach { sel ->
            if (sel == selectionMode) {
                Button(onClick = { onSelectSelectionMode(sel) }, modifier = Modifier.fillMaxWidth()) { Text(sel.title) }
            } else {
                OutlinedButton(onClick = { onSelectSelectionMode(sel) }, modifier = Modifier.fillMaxWidth()) { Text(sel.title) }
            }
        }
    }
    Text(selectionMode.ruleDescription, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Text("摄影频率")
        Text(cadenceMode, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
    if (togetherSession != null) {
        Text("状态：$eligibilityLabel · rev ${togetherSession.revision}", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        val resolved = togetherSession.myResolvedPrompt
        if (resolved != null) {
            val label = if (!resolved.fromLabel.isNullOrBlank()) "${resolved.fromLabel} · ${resolved.promptTitle}" else resolved.promptTitle
            Text(label, fontSize = 16.sp, fontFamily = FontFamily.Serif)
        } else {
            togetherSession.myCandidates.forEach { cand ->
                OutlinedButton(
                    onClick = { onSubmitChoice(cand.promptId) },
                    enabled = togetherSession.myChoiceId == null && !isBusy,
                    modifier = Modifier.fillMaxWidth().defaultMinSize(minHeight = 48.dp),
                ) {
                    Text(if (togetherSession.myChoiceId == cand.promptId) "${cand.promptTitle}（已选）" else cand.promptTitle)
                }
            }
        }
        if (togetherSession.status == "waiting_partner" || togetherSession.selectionLockedAt == null) {
            TextButton(onClick = onCancelSession) {
                Text("退出转个人（保留原有个人题，不重抽）", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    } else {
        Button(
            onClick = onStartToday,
            enabled = !isBusy,
            modifier = Modifier.fillMaxWidth().defaultMinSize(minHeight = 48.dp),
        ) { Text("开始今日摄影 / 预约") }
    }
    HorizontalDivider()
    TextButton(
        onClick = onOpenSharedPrivacy,
        modifier = Modifier.fillMaxWidth().defaultMinSize(minHeight = 48.dp),
    ) {
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text("共享信息与隐私")
            Text("›")
        }
    }
    if (!errorMessage.isNullOrBlank()) {
        Text(errorMessage, fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
    Spacer(Modifier.height(12.dp))
    TextButton(onClick = onRequestUnpair, modifier = Modifier.defaultMinSize(minHeight = 48.dp)) {
        Text("解除绑定", color = MaterialTheme.colorScheme.error)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SharedPrivacySettingsScreen(
    coordinator: TogetherCoordinator,
    onBack: () -> Unit,
) {
    val state by coordinator.uiState.collectAsState()
    val privacy = state.privacySettings

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("共享信息", fontFamily = FontFamily.Serif) },
                navigationIcon = {
                    TextButton(onClick = onBack, modifier = Modifier.defaultMinSize(minHeight = 48.dp)) {
                        Text("返回")
                    }
                },
            )
        },
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp, vertical = 20.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text(
                "个人作品保存在本机。参与共同摄影时，仅你选择共享的作品及必要信息会同步给拍摄伙伴；上传副本默认剥离 GPS 与敏感 EXIF。",
                fontSize = 13.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            HorizontalDivider()
            Text("可选共享信息（默认关闭）", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            PrivacyToggleRow("城市", privacy.shareCity) {
                coordinator.savePrivacySettings(privacy.copy(shareCity = it))
            }
            PrivacyToggleRow("天气", privacy.shareWeather) {
                coordinator.savePrivacySettings(privacy.copy(shareWeather = it))
            }
            PrivacyToggleRow("温度", privacy.shareTemperature) {
                coordinator.savePrivacySettings(privacy.copy(shareTemperature = it))
            }
            PrivacyToggleRow("拍摄方向", privacy.shareDirection) {
                coordinator.savePrivacySettings(privacy.copy(shareDirection = it))
            }
            PrivacyToggleRow("拍摄姿态", privacy.shareOrientation) {
                coordinator.savePrivacySettings(privacy.copy(shareOrientation = it))
            }
            PrivacyToggleRow("设备型号", privacy.shareDeviceModel) {
                coordinator.savePrivacySettings(privacy.copy(shareDeviceModel = it))
            }
            HorizontalDivider()
            Text(
                "当前版本采用匿名设备密钥身份，暂不支持跨设备账号找回；卸载重装后将生成新的匿名身份。",
                fontSize = 12.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

@Composable
private fun PrivacyToggleRow(label: String, checked: Boolean, onCheckedChange: (Boolean) -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth().defaultMinSize(minHeight = 48.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, fontSize = 15.sp)
        Switch(checked = checked, onCheckedChange = onCheckedChange)
    }
}

private fun formatInviteCode(code: String): String {
    val cleaned = code.uppercase().filter { it.isLetterOrDigit() }
    return if (cleaned.length == 8) "${cleaned.take(4)} ${cleaned.drop(4)}" else cleaned
}
