package app.luminous.core.together

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import app.luminous.BuildConfig
import app.luminous.core.album.SharedAlbumService
import app.luminous.core.auth.IdentityManager
import cn.jiguang.api.utils.JCollectionAuth
import cn.jpush.android.api.JPushInterface
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import org.json.JSONObject

sealed interface AndroidPushRoute {
    data class Partner(val pairingId: String? = null) : AndroidPushRoute
    data class Prompt(val sessionId: String? = null, val dayKey: String? = null) : AndroidPushRoute
    data class PromptSelect(val sessionId: String? = null, val dayKey: String? = null) : AndroidPushRoute
    data class Home(val sessionId: String? = null, val dayKey: String? = null) : AndroidPushRoute
    data class Artwork(val dayKey: String? = null, val sessionId: String? = null, val artworkId: String? = null) : AndroidPushRoute
    data class Letter(val artworkId: String? = null, val dayKey: String? = null) : AndroidPushRoute
}

sealed interface AndroidPushRegState {
    data object Idle : AndroidPushRegState
    data object Registering : AndroidPushRegState
    data class Registered(val timestampMillis: Long) : AndroidPushRegState
    data class Failed(val reason: String) : AndroidPushRegState

    fun summaryText(): String = when (this) {
        Idle -> "未注册"
        Registering -> "注册中"
        is Registered -> "已注册"
        is Failed -> "失败：$reason"
    }
}

object PushNotificationManager {
    const val PARTNER_CHANNEL_ID = "luminous_partner"
    const val EXTRA_PUSH_EXTRAS = "luminous_push_extras"

    private const val PREFS_NAME = "luminous_push_prefs"
    private const val KEY_PRIVACY_CONSENTED = "jpush_privacy_consented"
    private const val KEY_REG_ID = "jpush_registration_id"
    private const val KEY_UPLOADED_SIG = "jpush_uploaded_signature"
    private const val KEY_CONSUMED_EVENTS = "push_consumed_event_ids"

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    private val _permissionGranted = MutableStateFlow(true)
    val permissionGranted: StateFlow<Boolean> = _permissionGranted.asStateFlow()

    private val _registrationId = MutableStateFlow<String?>(null)
    val registrationId: StateFlow<String?> = _registrationId.asStateFlow()

    private val _registrationState = MutableStateFlow<AndroidPushRegState>(AndroidPushRegState.Idle)
    val registrationState: StateFlow<AndroidPushRegState> = _registrationState.asStateFlow()

    private val _lastRegisteredAt = MutableStateFlow<Long?>(null)
    val lastRegisteredAt: StateFlow<Long?> = _lastRegisteredAt.asStateFlow()

    private val _lastFailureReason = MutableStateFlow<String?>(null)
    val lastFailureReason: StateFlow<String?> = _lastFailureReason.asStateFlow()

    private val _lastEventType = MutableStateFlow<String?>(null)
    val lastEventType: StateFlow<String?> = _lastEventType.asStateFlow()

    private val _lastEventAt = MutableStateFlow<Long?>(null)
    val lastEventAt: StateFlow<Long?> = _lastEventAt.asStateFlow()

    private val _pendingRoute = MutableStateFlow<AndroidPushRoute?>(null)
    val pendingRoute: StateFlow<AndroidPushRoute?> = _pendingRoute.asStateFlow()

    @Volatile
    private var appInForeground = false

    @Volatile
    private var jpushInitialized = false

    @Volatile
    private var boundCoordinator: TogetherCoordinator? = null

    @Volatile
    private var boundIdentity: IdentityManager? = null

    @Volatile
    private var boundAlbumService: SharedAlbumService? = null

    fun bind(coordinator: TogetherCoordinator, identity: IdentityManager, albumService: SharedAlbumService) {
        boundCoordinator = coordinator
        boundIdentity = identity
        boundAlbumService = albumService
    }

    private fun resolveDeps(context: Context): Triple<TogetherCoordinator, IdentityManager, SharedAlbumService> {
        val c = boundCoordinator
        val i = boundIdentity
        val a = boundAlbumService
        if (c != null && i != null && a != null) {
            return Triple(c, i, a)
        }
        TogetherCoordinator(context.applicationContext)
        return Triple(boundCoordinator!!, boundIdentity!!, boundAlbumService!!)
    }

    fun setAppForeground(foreground: Boolean) {
        appInForeground = foreground
    }

    fun isAppForeground(): Boolean = appInForeground

    fun ensureNotificationChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
            val existing = manager.getNotificationChannel(PARTNER_CHANNEL_ID)
            if (existing == null) {
                val channel = NotificationChannel(
                    PARTNER_CHANNEL_ID,
                    "共同摄影",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ).apply {
                    description = "接收共同摄影、主题与快门状态更新"
                }
                manager.createNotificationChannel(channel)
            }
        }
    }

    fun refreshPermissionStatus(context: Context): Boolean {
        val granted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED &&
                NotificationManagerCompat.from(context).areNotificationsEnabled()
        } else {
            NotificationManagerCompat.from(context).areNotificationsEnabled()
        }
        _permissionGranted.value = granted
        return granted
    }

    fun initIfConsented(context: Context) {
        ensureNotificationChannel(context)
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (_registrationId.value == null) {
            _registrationId.value = prefs.getString(KEY_REG_ID, null)
        }
        if (prefs.getBoolean(KEY_PRIVACY_CONSENTED, false)) {
            initJPushSdk(context)
        }
    }

    fun grantPrivacyAndInit(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putBoolean(KEY_PRIVACY_CONSENTED, true).apply()
        initJPushSdk(context)
    }

    private fun initJPushSdk(context: Context) {
        if (jpushInitialized) return
        if (BuildConfig.JPUSH_APP_KEY.isBlank()) {
            _lastFailureReason.value = "JPUSH_APP_KEY 未配置"
            _registrationState.value = AndroidPushRegState.Failed("JPUSH_APP_KEY 未配置")
            return
        }
        runCatching {
            JCollectionAuth.setAuth(context.applicationContext, true)
            JPushInterface.setDebugMode(BuildConfig.DEBUG)
            JPushInterface.init(context.applicationContext)
            jpushInitialized = true
            val existingRegId = JPushInterface.getRegistrationID(context.applicationContext)
            if (!existingRegId.isNullOrBlank()) {
                onRegistrationIdReceived(context.applicationContext, existingRegId)
            }
        }.onFailure { err ->
            _lastFailureReason.value = err.message ?: "JPush 初始化失败"
            _registrationState.value = AndroidPushRegState.Failed(_lastFailureReason.value ?: "init_failed")
        }
    }

    fun onRegistrationIdReceived(context: Context, regId: String) {
        val trimmed = regId.trim()
        if (trimmed.isEmpty()) return
        val changed = trimmed != _registrationId.value
        _registrationId.value = trimmed
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit().putString(KEY_REG_ID, trimmed).apply()

        scope.launch {
            syncRegistrationIfEnabled(context.applicationContext, force = changed)
        }
    }

    suspend fun syncRegistrationIfEnabled(context: Context, force: Boolean = false) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (_registrationId.value == null) {
            _registrationId.value = prefs.getString(KEY_REG_ID, null)
        }
        val (coordinator, identity, service) = resolveDeps(context)
        if (!coordinator.uiState.value.privacySettings.sharedReminderEnabled) {
            return
        }
        if (!refreshPermissionStatus(context)) {
            return
        }
        initIfConsented(context)

        val regId = _registrationId.value
            ?: runCatching { JPushInterface.getRegistrationID(context.applicationContext) }.getOrNull()
                ?.takeIf { it.isNotBlank() }
                ?.also {
                    _registrationId.value = it
                    prefs.edit().putString(KEY_REG_ID, it).apply()
                }
            ?: return

        val session = identity.currentSession() ?: return
        val signature = "${session.userId}|$regId|production"
        if (!force && prefs.getString(KEY_UPLOADED_SIG, null) == signature && _registrationState.value is AndroidPushRegState.Registered) {
            return
        }

        _registrationState.value = AndroidPushRegState.Registering
        runCatching {
            identity.validAccessToken()
            service.registerJPushToken(regId, environment = "production")
        }.onSuccess {
            val now = System.currentTimeMillis()
            _lastRegisteredAt.value = now
            _lastFailureReason.value = null
            _registrationState.value = AndroidPushRegState.Registered(now)
            prefs.edit().putString(KEY_UPLOADED_SIG, signature).apply()
        }.onFailure { err ->
            val msg = err.message ?: "upload_failed"
            _lastFailureReason.value = msg
            _registrationState.value = AndroidPushRegState.Failed(msg)
        }
    }

    suspend fun disableRemoteRegistration(context: Context) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit().remove(KEY_UPLOADED_SIG).apply()
        val (_, identity, service) = resolveDeps(context)
        if (identity.currentSession() == null) {
            _registrationState.value = AndroidPushRegState.Idle
            return
        }
        runCatching {
            identity.validAccessToken()
            service.disablePushToken()
        }.onSuccess {
            _registrationState.value = AndroidPushRegState.Idle
            _lastFailureReason.value = null
        }.onFailure { err ->
            val msg = err.message ?: "disable_failed"
            _lastFailureReason.value = msg
            _registrationState.value = AndroidPushRegState.Failed(msg)
        }
    }

    fun maskedTokenSummary(): String {
        val token = _registrationId.value ?: return "未获取"
        if (token.length <= 10) return "****"
        return "${token.take(5)}...${token.takeLast(5)}"
    }

    fun hasConsumedEvent(context: Context, eventId: String): Boolean {
        if (eventId.isBlank()) return false
        val list = loadConsumedEvents(context)
        return list.contains(eventId)
    }

    fun markEventConsumed(context: Context, eventId: String) {
        if (eventId.isBlank()) return
        val list = loadConsumedEvents(context).toMutableList()
        if (list.contains(eventId)) return
        list.add(eventId)
        while (list.size > 100) {
            list.removeAt(0)
        }
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit().putString(KEY_CONSUMED_EVENTS, list.joinToString("\n")).apply()
    }

    private fun loadConsumedEvents(context: Context): List<String> {
        val raw = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_CONSUMED_EVENTS, null).orEmpty()
        if (raw.isBlank()) return emptyList()
        return raw.split('\n').filter { it.isNotBlank() }
    }

    fun handleMessageArrived(context: Context, notificationId: Int, extrasJson: String?) {
        val parsed = parseExtras(extrasJson)
        if (!parsed.eventType.isNullOrBlank()) {
            _lastEventType.value = parsed.eventType
            _lastEventAt.value = System.currentTimeMillis()
        }
        if (!parsed.eventId.isNullOrBlank()) {
            markEventConsumed(context, parsed.eventId)
        }
        if (appInForeground && notificationId != 0) {
            // Suppress duplicate system notification while app is in foreground;
            // foreground refresh drives PartnerEventTracker + GlobalPartnerBannerOverlay.
            runCatching { JPushInterface.clearNotificationById(context, notificationId) }
        }
        scope.launch {
            resolveDeps(context).first.refreshOnForeground()
        }
    }

    fun handleNotificationOpened(context: Context, extrasJson: String?) {
        val parsed = parseExtras(extrasJson)
        if (!parsed.eventType.isNullOrBlank()) {
            _lastEventType.value = parsed.eventType
            _lastEventAt.value = System.currentTimeMillis()
        }
        if (!parsed.eventId.isNullOrBlank()) {
            markEventConsumed(context, parsed.eventId)
        }
        if (parsed.route != null) {
            _pendingRoute.value = parsed.route
        }
        scope.launch {
            resolveDeps(context).first.refreshOnForeground()
        }
    }

    fun consumePendingRoute() {
        _pendingRoute.value = null
    }

    fun openSystemNotificationSettings(context: Context) {
        val intent = Intent().apply {
            action = Settings.ACTION_APPLICATION_DETAILS_SETTINGS
            data = Uri.fromParts("package", context.packageName, null)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
    }

    private data class ParsedExtras(
        val eventId: String?,
        val eventType: String?,
        val route: AndroidPushRoute?,
    )

    private fun parseExtras(extrasJson: String?): ParsedExtras {
        if (extrasJson.isNullOrBlank()) return ParsedExtras(null, null, null)
        return runCatching {
            val obj = JSONObject(extrasJson)
            val eventId = obj.optString("eventId").takeIf { it.isNotBlank() }
            val eventType = obj.optString("eventType").takeIf { it.isNotBlank() }
            val pairingId = obj.optString("pairingId").takeIf { it.isNotBlank() }
            val sessionId = obj.optString("sessionId").takeIf { it.isNotBlank() }
            val dayKey = obj.optString("dayKey").takeIf { it.isNotBlank() }
            val artworkId = obj.optString("artworkId").takeIf { it.isNotBlank() }

            val route = when (eventType) {
                "pairing_established" -> AndroidPushRoute.Partner(pairingId)
                "pairing_dissolved" -> AndroidPushRoute.Partner(null)
                "prompt_selected" -> AndroidPushRoute.Prompt(sessionId, dayKey)
                "prompt_reset" -> AndroidPushRoute.PromptSelect(sessionId, dayKey)
                "partner_captured", "partner_shutter_reset" -> AndroidPushRoute.Home(sessionId, dayKey)
                "artwork_ready", "half_frame_ready", "double_exposure_ready" ->
                    AndroidPushRoute.Artwork(dayKey, sessionId, artworkId)
                "reply_received" -> AndroidPushRoute.Letter(artworkId, dayKey)
                else -> null
            }
            ParsedExtras(eventId, eventType, route)
        }.getOrDefault(ParsedExtras(null, null, null))
    }
}
