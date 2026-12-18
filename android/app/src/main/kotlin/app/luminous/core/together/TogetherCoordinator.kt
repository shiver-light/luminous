package app.luminous.core.together

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import app.luminous.core.album.SharedAlbumService
import app.luminous.core.album.SharedArtworkPayload
import app.luminous.core.auth.DeviceIdentityStore
import app.luminous.core.auth.IdentityManager
import app.luminous.core.auth.KeystoreCredentialStorage
import app.luminous.core.network.ApiClient
import app.luminous.core.network.ApiConfiguration
import app.luminous.core.network.ApiException
import app.luminous.core.pairing.PairingService
import app.luminous.core.pairing.PairingStatusPayload
import app.luminous.core.photosync.PhotoSyncService
import app.luminous.core.photosync.SharedPhotoPayload
import app.luminous.core.session.SharedSessionPayload
import app.luminous.core.session.SharedSessionService
import app.luminous.core.session.TogetherCadencePayload
import app.luminous.core.session.TogetherPreferencesPayload
import app.luminous.core.session.TogetherSessionPayload
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.security.MessageDigest
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.UUID

@Serializable
enum class TogetherShutterSyncPhase {
    UNCONSUMED,
    CONSUMED,
    WITHDRAWN,
}

@Serializable
data class TogetherShutterSyncRecord(
    val dayKey: String,
    val sessionId: String? = null,
    val phase: TogetherShutterSyncPhase,
    val needsSync: Boolean,
    val updatedAtEpochMillis: Long,
)

@Serializable
enum class TogetherPendingOpType {
    SHOOT,
    RESET_SHUTTER,
}

@Serializable
data class TogetherPendingOp(
    val operationId: String,
    val operationType: TogetherPendingOpType,
    val pairingId: String,
    val sessionId: String,
    val userId: String,
    val dayKey: String,
    val expectedRevision: Long? = null,
    val captureFormat: String? = null,
    val captureFailed: Boolean = false,
    val createdAtEpochMillis: Long,
    val retryCount: Int = 0,
    val nextRetryAtEpochMillis: Long = 0L,
)

enum class TogetherParticipantProgress {
    UNKNOWN,
    AVAILABLE,
    CAPTURED,
    SYNCING,
    UPLOADED,
    DEVELOPING,
    REVEALED,
    WITHDRAW_PENDING,
    FAILED,
    UNAVAILABLE,
}

data class TogetherProgressSnapshot(
    val myProgress: TogetherParticipantProgress,
    val partnerProgress: TogetherParticipantProgress,
    val myName: String,
    val partnerName: String,
    val myChromaHex: String? = null,
    val partnerChromaHex: String? = null,
    val finalRevealAt: Instant? = null,
    val myShotAt: Instant? = null,
    val partnerShotAt: Instant? = null,
    val isStale: Boolean = false,
    val isRevealed: Boolean = false,
    val statusHint: String? = null,
)

object TogetherProgressResolver {
    fun parseInstant(raw: String?): Instant? =
        if (raw.isNullOrBlank()) null else runCatching { Instant.parse(raw) }.getOrNull()

    fun resolve(
        session: TogetherSessionPayload?,
        myUserId: String?,
        myName: String,
        partnerName: String,
        localShutterConsumed: Boolean,
        shutterRecord: TogetherShutterSyncRecord?,
        pendingOps: List<TogetherPendingOp>,
        syncTasks: List<PhotoSyncTask>,
        sessionPhotos: List<SharedPhotoPayload>,
        partnerPhotoAvailable: Boolean,
        myChromaHex: String?,
        partnerChromaHex: String?,
        isStale: Boolean,
        now: Instant = Instant.now(),
        zoneId: ZoneId = ZoneId.systemDefault(),
    ): TogetherProgressSnapshot {
        if (session == null) {
            val hasWithdraw = pendingOps.any { it.operationType == TogetherPendingOpType.RESET_SHUTTER } ||
                (shutterRecord?.needsSync == true && shutterRecord.phase == TogetherShutterSyncPhase.WITHDRAWN)
            val myProg = when {
                hasWithdraw -> TogetherParticipantProgress.WITHDRAW_PENDING
                localShutterConsumed -> TogetherParticipantProgress.CAPTURED
                else -> TogetherParticipantProgress.AVAILABLE
            }
            return TogetherProgressSnapshot(
                myProgress = myProg,
                partnerProgress = TogetherParticipantProgress.UNKNOWN,
                myName = myName,
                partnerName = partnerName,
                isStale = isStale,
                isRevealed = false,
                statusHint = if (isStale) "暂未同步。" else null,
            )
        }

        val isA = session.userAId == myUserId
        val myShotAt = parseInstant(if (isA) session.userAShotAt else session.userBShotAt)
        val partnerShotAt = parseInstant(if (isA) session.userBShotAt else session.userAShotAt)
        val hasPendingWithdraw = pendingOps.any { it.operationType == TogetherPendingOpType.RESET_SHUTTER && it.sessionId == session.sessionId }
        val hasPendingShoot = pendingOps.any { it.operationType == TogetherPendingOpType.SHOOT && it.sessionId == session.sessionId }
        val hasActiveUpload = syncTasks.any {
            it.sessionId == session.sessionId &&
                (it.state == PhotoSyncTaskState.PENDING ||
                    it.state == PhotoSyncTaskState.UPLOADING ||
                    it.state == PhotoSyncTaskState.RETRY_SCHEDULED)
        }
        val myServerUploaded = session.myStatus?.photoUploaded == true ||
            (myUserId != null && sessionPhotos.any { it.uploaderUserId == myUserId })
        val partnerServerUploaded = session.partnerStatus?.photoUploaded == true ||
            (myUserId != null && sessionPhotos.any { it.uploaderUserId != myUserId })
        val myServerShot = (session.myStatus?.shutterConsumed == true) || (myShotAt != null)
        val partnerServerShot = (session.partnerStatus?.shutterConsumed == true) || (partnerShotAt != null)
        val myCaptureFailed = session.myStatus?.captureFailed == true

        val finalRevealAt = parseInstant(session.revealStatus?.finalRevealAt)
            ?: sessionPhotos.mapNotNull { parseInstant(it.revealAt) }.maxOrNull()
        val mutualReady = (session.revealStatus?.ready == true) ||
            (myServerShot && partnerServerShot && myServerUploaded && partnerServerUploaded &&
                (partnerPhotoAvailable || sessionPhotos.any { it.uploaderUserId != myUserId && it.downloadAllowed }) &&
                (finalRevealAt == null || !finalRevealAt.isAfter(now)))

        val myProgress = when {
            hasPendingWithdraw -> TogetherParticipantProgress.WITHDRAW_PENDING
            myCaptureFailed -> TogetherParticipantProgress.FAILED
            mutualReady && !hasActiveUpload && !hasPendingShoot -> TogetherParticipantProgress.REVEALED
            hasActiveUpload || hasPendingShoot -> TogetherParticipantProgress.SYNCING
            myServerUploaded && myServerShot && partnerServerUploaded && partnerServerShot -> TogetherParticipantProgress.DEVELOPING
            myServerUploaded -> TogetherParticipantProgress.UPLOADED
            localShutterConsumed || myServerShot -> TogetherParticipantProgress.CAPTURED
            else -> TogetherParticipantProgress.AVAILABLE
        }

        val partnerProgress = when {
            session.status == "expired" || session.status == "cancelled" -> TogetherParticipantProgress.UNAVAILABLE
            mutualReady -> TogetherParticipantProgress.REVEALED
            myServerUploaded && myServerShot && partnerServerUploaded && partnerServerShot -> TogetherParticipantProgress.DEVELOPING
            partnerServerUploaded -> TogetherParticipantProgress.UPLOADED
            partnerServerShot -> TogetherParticipantProgress.CAPTURED
            isStale -> TogetherParticipantProgress.UNKNOWN
            else -> TogetherParticipantProgress.AVAILABLE
        }

        val isRevealed = myProgress == TogetherParticipantProgress.REVEALED &&
            partnerProgress == TogetherParticipantProgress.REVEALED
        val statusHint = when {
            isRevealed -> null
            myProgress == TogetherParticipantProgress.SYNCING -> "正在同步。"
            (myProgress == TogetherParticipantProgress.UPLOADED || myProgress == TogetherParticipantProgress.CAPTURED) &&
                partnerProgress == TogetherParticipantProgress.AVAILABLE -> "等待另一半。"
            (myProgress == TogetherParticipantProgress.UPLOADED || myProgress == TogetherParticipantProgress.CAPTURED) &&
                partnerProgress == TogetherParticipantProgress.CAPTURED -> "另一半正在路上。"
            myProgress == TogetherParticipantProgress.DEVELOPING &&
                partnerProgress == TogetherParticipantProgress.DEVELOPING ->
                finalRevealAt?.let { formatRevealCaption(it, now, zoneId) } ?: "等待显影。"
            isStale -> "暂未同步。"
            else -> null
        }

        return TogetherProgressSnapshot(
            myProgress = myProgress,
            partnerProgress = partnerProgress,
            myName = myName,
            partnerName = partnerName,
            myChromaHex = if (isRevealed) myChromaHex else null,
            partnerChromaHex = if (isRevealed) partnerChromaHex else null,
            finalRevealAt = finalRevealAt,
            myShotAt = myShotAt,
            partnerShotAt = partnerShotAt,
            isStale = isStale,
            isRevealed = isRevealed,
            statusHint = statusHint,
        )
    }

    fun formatRevealCaption(revealAt: Instant, now: Instant, zoneId: ZoneId = ZoneId.systemDefault()): String {
        val revealZoned = revealAt.atZone(zoneId)
        val nowZoned = now.atZone(zoneId)
        val hhmm = DateTimeFormatter.ofPattern("HH:mm").format(revealZoned)
        val revealDate = revealZoned.toLocalDate()
        val nowDate = nowZoned.toLocalDate()
        return when {
            revealDate == nowDate -> "$hhmm 共同显影"
            revealDate == nowDate.plusDays(1) -> "明天 $hhmm 共同显影"
            else -> "$hhmm 共同显影"
        }
    }
}

data class TogetherUiState(
    val relationshipState: BetweenUsRelationshipState = BetweenUsRelationshipState.UNREGISTERED,
    val pairingStatus: PairingStatusPayload? = null,
    val currentSession: SharedSessionPayload? = null,
    val sessionPhotos: List<SharedPhotoPayload> = emptyList(),
    val partnerPhotoBytes: ByteArray? = null,
    val partnerDisplayBitmap: android.graphics.Bitmap? = null,
    val composedManifest: TogetherComposedManifest? = null,
    val sharedArtworks: List<SharedArtworkPayload> = emptyList(),
    val syncTasks: List<PhotoSyncTask> = emptyList(),
    val privacySettings: TogetherPrivacySettings = TogetherPrivacySettings(),
    val isTogetherScope: Boolean = false,
    val draftCaptureFormat: TogetherCaptureMode = TogetherCaptureMode.SAME_PROMPT,
    val selectedMode: TogetherCaptureMode = TogetherCaptureMode.SAME_PROMPT,
    val captureSchedule: CaptureSchedule = CaptureSchedule.SAME_DAY,
    val togetherInspirationMode: TogetherInspirationMode = TogetherInspirationMode.CHOOSE_ONE_OF_THREE,
    val selectionMode: TogetherSelectionMode = TogetherSelectionMode.THREE_CHOICE,
    val togetherSession: TogetherSessionPayload? = null,
    val togetherPreferences: TogetherPreferencesPayload? = null,
    val cadenceState: TogetherCadencePayload? = null,
    val statusBanner: String? = null,
    val activePartnerBanner: PartnerEvent? = null,
    val displayName: String = "L.",
    val userProfile: app.luminous.core.auth.UserProfile = app.luminous.core.auth.UserProfile(),
    val partnerProfile: app.luminous.core.auth.PartnerProfile? = null,
    val currentUserId: String? = null,
    val shutterSyncRecord: TogetherShutterSyncRecord? = null,
    val pendingOps: List<TogetherPendingOp> = emptyList(),
    val lastSyncFailed: Boolean = false,
    val isBusy: Boolean = false,
    val errorMessage: String? = null,
) {
    val isPaired: Boolean
        get() = relationshipState == BetweenUsRelationshipState.PAIRED && pairingStatus?.status == "active"

    val partnerDisplayInitial: String
        get() = app.luminous.core.auth.DisplayNameResolver.sanitizeNickname(partnerProfile?.nickname) ?: "R."

    val isCaptureFormatLocked: Boolean
        get() = togetherSession?.captureFormatLocked == true

    val confirmedCaptureFormat: TogetherCaptureMode?
        get() {
            if (!isCaptureFormatLocked) return null
            val raw = togetherSession?.confirmedCaptureFormat ?: togetherSession?.captureFormat ?: return null
            return TogetherCoordinator.modeFromWire(raw)
        }

    val effectiveCaptureFormat: TogetherCaptureMode
        get() = confirmedCaptureFormat ?: draftCaptureFormat
}

class TogetherCoordinator(
    context: Context,
    configuration: ApiConfiguration = ApiConfiguration(),
) {
    private val appContext = context.applicationContext
    private val prefs = appContext.getSharedPreferences("between_us_state", Context.MODE_PRIVATE)
    private val coordinatorScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val progressMutex = Mutex()
    private val eventTracker by lazy { PartnerEventTracker(prefs) }
    private val bannerQueue = ArrayDeque<PartnerEvent>()
    private var bannerDismissJob: kotlinx.coroutines.Job? = null
    @Volatile
    private var isAppInForeground = true
    @Volatile
    private var hasHydratedPairingState = false
    @Volatile
    private var hasHydratedSessionState = false
    @Volatile
    private var lastPairingStatusCheckAtMs = 0L
    @Volatile
    private var consecutiveNetworkFailures = 0
    @Volatile
    private var hadNetworkLoss = false
    private var downloadedPartnerPhotoId: String? = null
    private var downloadedPartnerContentSha256: String? = null
    private var partnerRenderCacheKey: PartnerRenderCacheKey? = null

    private data class PartnerRenderCacheKey(
        val sessionId: String,
        val photoId: String,
        val contentSha256: String,
        val renderMetaHash: String,
        val filmProfileVersion: Int,
        val paperTemplateVersion: Int,
        val renderAlgorithmVersion: Int,
    ) {
        companion object {
            fun make(sessionId: String, photo: SharedPhotoPayload): PartnerRenderCacheKey {
                val meta = photo.renderMeta.orEmpty()
                val digest = java.security.MessageDigest.getInstance("SHA-256").digest(meta.toByteArray(Charsets.UTF_8))
                val metaHash = digest.joinToString("") { "%02x".format(it) }
                return PartnerRenderCacheKey(
                    sessionId = sessionId,
                    photoId = photo.photoId,
                    contentSha256 = photo.contentSha256.orEmpty(),
                    renderMetaHash = metaHash,
                    filmProfileVersion = 2,
                    paperTemplateVersion = 2,
                    renderAlgorithmVersion = TogetherComposedManifest.CURRENT_COMPOSER_VERSION,
                )
            }
        }
    }
    private var attachedArtworkDao: app.luminous.core.storage.db.ArtworkDao? = null
    private var attachedPhotoStorage: app.luminous.core.storage.PhotoStorageService? = null

    fun attachPersistence(
        artworkDao: app.luminous.core.storage.db.ArtworkDao,
        photoStorage: app.luminous.core.storage.PhotoStorageService,
    ) {
        attachedArtworkDao = artworkDao
        attachedPhotoStorage = photoStorage
    }
    private val json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
    }

    val apiClient = ApiClient(configuration)
    private val credentialStorage = KeystoreCredentialStorage(appContext)
    private val identityStore = DeviceIdentityStore(credentialStorage)
    val identityManager = IdentityManager(apiClient, identityStore, credentialStorage).also { mgr ->
        apiClient.unauthorizedTokenRefresher = { mgr.forceRefreshAccessToken() }
    }
    val pairingService = PairingService(apiClient, identityStore)
    val sessionService = SharedSessionService(apiClient, identityStore)
    val photoSyncService = PhotoSyncService(apiClient, identityStore)
    val albumService = SharedAlbumService(apiClient, identityStore)
    val syncQueue = PhotoSyncQueue(appContext.filesDir, json)

    private val _uiState = MutableStateFlow(loadInitialState().also { initial ->
        if (initial.pairingStatus != null) hasHydratedPairingState = true
        if (initial.togetherSession != null) hasHydratedSessionState = true
    })
    val uiState: StateFlow<TogetherUiState> = _uiState.asStateFlow()

    fun setAppForeground(inForeground: Boolean) {
        val wasForeground = isAppInForeground
        isAppInForeground = inForeground
        if (inForeground && !wasForeground) {
            val st = _uiState.value
            if (st.isPaired || st.relationshipState == BetweenUsRelationshipState.INVITATION_PENDING) {
                coordinatorScope.launch {
                    refreshOnForeground()
                }
            }
        }
    }

    fun enqueuePartnerEvents(events: List<PartnerEvent>) {
        if (events.isEmpty()) return
        synchronized(bannerQueue) {
            for (event in events) {
                if (PushNotificationManager.hasConsumedEvent(appContext, event.dedupeKey)) continue
                if (event.type is PartnerEventType.ArtworkReady) {
                    bannerQueue.removeAll { it.type is PartnerEventType.PartnerCaptured }
                    val active = _uiState.value.activePartnerBanner
                    if (active != null && active.type is PartnerEventType.PartnerCaptured) {
                        bannerDismissJob?.cancel()
                        _uiState.update { it.copy(activePartnerBanner = null) }
                    }
                }
                if (_uiState.value.activePartnerBanner?.dedupeKey == event.dedupeKey) continue
                if (bannerQueue.any { it.dedupeKey == event.dedupeKey }) continue
                PushNotificationManager.markEventConsumed(appContext, event.dedupeKey)
                bannerQueue.addLast(event)
            }
            presentNextBannerIfIdleLocked()
        }
    }

    fun dismissActivePartnerBanner() {
        synchronized(bannerQueue) {
            bannerDismissJob?.cancel()
            bannerDismissJob = null
            _uiState.update { it.copy(activePartnerBanner = null) }
            coordinatorScope.launch {
                kotlinx.coroutines.delay(180L)
                synchronized(bannerQueue) {
                    presentNextBannerIfIdleLocked()
                }
            }
        }
    }

    private fun presentNextBannerIfIdleLocked() {
        if (_uiState.value.activePartnerBanner != null || bannerQueue.isEmpty()) return
        val next = bannerQueue.removeFirst()
        _uiState.update { it.copy(activePartnerBanner = next) }
        bannerDismissJob?.cancel()
        bannerDismissJob = coordinatorScope.launch {
            kotlinx.coroutines.delay(3_000L)
            dismissActivePartnerBanner()
        }
    }

    init {
        PushNotificationManager.bind(this, identityManager, albumService)
        registerNetworkCallback()
        coordinatorScope.launch {
            val st = _uiState.value
            val hasPending = st.shutterSyncRecord?.needsSync == true ||
                prefs.getString("pending_reset_session_id", null) != null ||
                prefs.getString("pending_shoot_session_id", null) != null
            if (st.isPaired && hasPending) {
                refreshOnForeground()
            }
        }
        coordinatorScope.launch {
            while (true) {
                if (!isAppInForeground) {
                    kotlinx.coroutines.delay(1_000L)
                    continue
                }
                val delayMs = recommendedPollIntervalMillis()
                if (delayMs <= 0L) {
                    kotlinx.coroutines.delay(2_000L)
                    continue
                }
                kotlinx.coroutines.delay(delayMs)
                if (!isAppInForeground) continue
                val st = _uiState.value
                if ((st.isPaired || st.relationshipState == BetweenUsRelationshipState.INVITATION_PENDING) && !st.isBusy) {
                    runCatching { refreshTogetherProgress() }
                }
            }
        }
    }

    private fun registerNetworkCallback() {
        runCatching {
            val cm = appContext.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return
            cm.registerDefaultNetworkCallback(object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) {
                    val caps = cm.getNetworkCapabilities(network)
                    val validated = caps?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true
                    if (!validated) return
                    val hasPending = _uiState.value.shutterSyncRecord?.needsSync == true ||
                        prefs.getString("pending_reset_session_id", null) != null ||
                        prefs.getString("pending_shoot_session_id", null) != null
                    if (hadNetworkLoss || hasPending) {
                        hadNetworkLoss = false
                        coordinatorScope.launch {
                            val st = _uiState.value
                            if (st.isPaired) {
                                retryPendingResetIfNeeded()
                                retryPendingShootIfNeeded()
                                refreshAll()
                            } else if (st.relationshipState == BetweenUsRelationshipState.INVITATION_PENDING) {
                                refreshAll()
                            }
                        }
                    }
                }

                override fun onLost(network: Network) {
                    hadNetworkLoss = true
                }
            })
        }
    }

    private fun loadPendingOps(): List<TogetherPendingOp> {
        val raw = prefs.getString("pending_ops_json", null) ?: return emptyList()
        return runCatching { json.decodeFromString<List<TogetherPendingOp>>(raw) }.getOrDefault(emptyList())
    }

    private fun savePendingOps(ops: List<TogetherPendingOp>) {
        if (ops.isEmpty()) {
            prefs.edit().remove("pending_ops_json").apply()
        } else {
            prefs.edit().putString("pending_ops_json", json.encodeToString(ops)).apply()
        }
        _uiState.update { it.copy(pendingOps = ops) }
    }

    private fun enqueuePendingOp(op: TogetherPendingOp) {
        val next = loadPendingOps().filterNot {
            it.sessionId == op.sessionId && it.userId == op.userId
        } + op
        savePendingOps(next)
    }

    fun recommendedPollIntervalMillis(): Long {
        val st = _uiState.value
        if (st.relationshipState == BetweenUsRelationshipState.INVITATION_PENDING) {
            if (consecutiveNetworkFailures > 0) {
                val steps = longArrayOf(10_000L, 20_000L, 40_000L, 60_000L, 120_000L)
                return steps[(consecutiveNetworkFailures - 1).coerceIn(0, steps.lastIndex)]
            }
            return 4_000L
        }
        if (!st.isPaired) return 0L
        if (consecutiveNetworkFailures > 0) {
            val steps = longArrayOf(10_000L, 20_000L, 40_000L, 60_000L, 120_000L)
            return steps[(consecutiveNetworkFailures - 1).coerceIn(0, steps.lastIndex)]
        }
        val ts = st.togetherSession ?: return 8_000L
        if (ts.selectionLockedAt == null && ts.selectionMode == "chooseOneOfThree") return 4_000L
        val myIsA = ts.userAId == st.currentUserId
        val myShot = if (myIsA) ts.userAShotAt != null else ts.userBShotAt != null
        val partnerShot = if (myIsA) ts.userBShotAt != null else ts.userAShotAt != null
        val hasActiveUpload = st.syncTasks.any {
            it.sessionId == ts.sessionId &&
                it.state != PhotoSyncTaskState.COMPLETED &&
                it.state != PhotoSyncTaskState.CANCELLED
        }
        if (ts.revealStatus?.ready == true && st.composedManifest?.dayKey == ts.sessionDate && !hasActiveUpload) {
            return 30_000L
        }
        if (myShot && partnerShot && hasActiveUpload) return 10_000L
        if (myShot || partnerShot) return 8_000L
        return 8_000L
    }

    suspend fun refreshTogetherProgress() {
        progressMutex.withLock {
            val st = _uiState.value
            val isPending = st.relationshipState == BetweenUsRelationshipState.INVITATION_PENDING
            if (!st.isPaired && !isPending) return
            try {
                identityManager.validAccessToken()
                if (isPending) {
                    val status = pairingService.fetchStatus()
                    lastPairingStatusCheckAtMs = System.currentTimeMillis()
                    consecutiveNetworkFailures = 0
                    _uiState.update { it.copy(lastSyncFailed = false) }
                    applyPairingStatus(status, _uiState.value.currentUserId)
                    if (status.status == "active") {
                        refreshAll()
                    }
                    return
                }

                val nowMs = System.currentTimeMillis()
                if (nowMs - lastPairingStatusCheckAtMs >= 10_000L) {
                    val latestPairing = pairingService.fetchStatus()
                    lastPairingStatusCheckAtMs = nowMs
                    applyPairingStatus(latestPairing, _uiState.value.currentUserId)
                    if (!_uiState.value.isPaired) {
                        consecutiveNetworkFailures = 0
                        _uiState.update { it.copy(lastSyncFailed = false) }
                        return
                    }
                }

                retryPendingResetIfNeeded()
                retryPendingShootIfNeeded()
                val today = LocalDate.now().toString()
                val prevRev = _uiState.value.togetherSession?.revision
                val prevPartnerUp = _uiState.value.togetherSession?.partnerStatus?.photoUploaded
                val prevReveal = _uiState.value.togetherSession?.revealStatus?.ready
                val ts = sessionService.fetchCurrentTogether(today)
                if (ts != null) {
                    consecutiveNetworkFailures = 0
                    _uiState.update { it.copy(lastSyncFailed = false) }
                    applyTogetherSessionIfNewer(ts)
                    val cur = _uiState.value
                    val hasActiveTasks = cur.syncTasks.any {
                        it.state != PhotoSyncTaskState.COMPLETED &&
                            it.state != PhotoSyncTaskState.CANCELLED
                    }
                    val needsPhotoSync = (prevRev != ts.revision) ||
                        (prevPartnerUp != ts.partnerStatus?.photoUploaded) ||
                        (prevReveal != ts.revealStatus?.ready) ||
                        (ts.userAShotAt != null && ts.userBShotAt != null && cur.partnerPhotoBytes == null) ||
                        hasActiveTasks
                    if (needsPhotoSync) {
                        syncTogetherSessionPhotos(ts)
                    }
                } else {
                    consecutiveNetworkFailures = 0
                    _uiState.update { it.copy(lastSyncFailed = false) }
                    loadOrCreateDayContext()
                }
            } catch (ex: ApiException.HttpStatus) {
                if (ex.statusCode == 409) {
                    runCatching { pairingService.fetchStatus() }.getOrNull()?.let { latest ->
                        lastPairingStatusCheckAtMs = System.currentTimeMillis()
                        applyPairingStatus(latest, _uiState.value.currentUserId)
                    }
                }
                consecutiveNetworkFailures += 1
                _uiState.update { it.copy(lastSyncFailed = true) }
            } catch (_: Exception) {
                consecutiveNetworkFailures += 1
                _uiState.update { it.copy(lastSyncFailed = true) }
            }
        }
    }

    private fun saveShutterSyncRecord(record: TogetherShutterSyncRecord?) {
        if (record != null) {
            prefs.edit().putString("shutter_sync_record_json", json.encodeToString(record)).apply()
        } else {
            prefs.edit().remove("shutter_sync_record_json").apply()
        }
        _uiState.update { it.copy(shutterSyncRecord = record) }
    }

    private fun loadInitialState(): TogetherUiState {
        val today = LocalDate.now().toString()
        val cachedPairing = prefs.getString("cached_pairing_json", null)?.let { raw ->
            runCatching { json.decodeFromString<PairingStatusPayload>(raw) }.getOrNull()
        }
        val cachedSession = prefs.getString("cached_together_session_json", null)?.let { raw ->
            runCatching { json.decodeFromString<TogetherSessionPayload>(raw) }.getOrNull()
        }?.takeIf { it.sessionDate >= today || it.captureSchedule == "acrossDays" }
        val syncRecord = prefs.getString("shutter_sync_record_json", null)?.let { raw ->
            runCatching { json.decodeFromString<TogetherShutterSyncRecord>(raw) }.getOrNull()
        }?.takeIf { it.dayKey == today }
        val privacy = prefs.getString("privacy_settings_json", null)?.let { raw ->
            runCatching { json.decodeFromString<TogetherPrivacySettings>(raw) }.getOrNull()
        } ?: TogetherPrivacySettings()
        val session = identityManager.currentSession()
        val relState = when (cachedPairing?.status) {
            "active" -> BetweenUsRelationshipState.PAIRED
            "pending" -> BetweenUsRelationshipState.INVITATION_PENDING
            "dissolved", "none" -> BetweenUsRelationshipState.UNPAIRED
            else -> if (session != null) BetweenUsRelationshipState.UNPAIRED else BetweenUsRelationshipState.UNREGISTERED
        }
        val lockedMode = if (cachedSession?.captureFormatLocked == true) {
            modeFromWire(cachedSession.confirmedCaptureFormat ?: cachedSession.captureFormat)
        } else {
            TogetherCaptureMode.SAME_PROMPT
        }
        // Clean up legacy pending keys safely without triggering unintended resets on normal shots.
        if (prefs.getString("pending_reset_session_id", null) != null &&
            (syncRecord?.phase != TogetherShutterSyncPhase.WITHDRAWN || !syncRecord.needsSync)
        ) {
            prefs.edit().remove("pending_reset_session_id").apply()
        }
        prefs.edit().remove("pending_shoot_session_id").apply()
        val pendingOps = loadPendingOps()
        val cachedUserProfile = prefs.getString("user_profile_json", null)?.let { raw ->
            runCatching { json.decodeFromString<app.luminous.core.auth.UserProfile>(raw) }.getOrNull()
        } ?: app.luminous.core.auth.UserProfile()
        val cachedPartnerProfile = if (relState == BetweenUsRelationshipState.PAIRED) {
            prefs.getString("partner_profile_json", null)?.let { raw ->
                runCatching { json.decodeFromString<app.luminous.core.auth.PartnerProfile>(raw) }.getOrNull()
            }
        } else {
            null
        }
        return TogetherUiState(
            relationshipState = relState,
            pairingStatus = cachedPairing,
            privacySettings = privacy,
            displayName = identityManager.displayName(),
            userProfile = cachedUserProfile,
            partnerProfile = cachedPartnerProfile,
            currentUserId = session?.userId,
            togetherSession = cachedSession,
            selectedMode = lockedMode,
            shutterSyncRecord = syncRecord,
            pendingOps = pendingOps,
        )
    }

    fun selectMode(mode: TogetherCaptureMode) {
        if (_uiState.value.isCaptureFormatLocked) {
            _uiState.update { it.copy(statusBanner = "今日摄影形式已确定。") }
            return
        }
        _uiState.update { state ->
            val nextSel = if (mode == TogetherCaptureMode.SAME_PROMPT && state.selectionMode == TogetherSelectionMode.PICK_FOR_PARTNER) {
                TogetherSelectionMode.THREE_CHOICE
            } else {
                state.selectionMode
            }
            state.copy(
                draftCaptureFormat = mode,
                selectedMode = mode,
                captureSchedule = CaptureSchedule.SAME_DAY,
                selectionMode = nextSel,
            )
        }
    }

    fun selectSchedule(schedule: CaptureSchedule) {
        _uiState.update { state ->
            val effective = if (state.selectedMode == TogetherCaptureMode.SAME_PROMPT) CaptureSchedule.SAME_DAY else schedule
            state.copy(captureSchedule = effective)
        }
    }

    suspend fun loadOrCreateDayContext() {
        _uiState.update { it.copy(isBusy = true, errorMessage = null) }
        try {
            identityManager.validAccessToken()
            retryPendingResetIfNeeded()
            retryPendingShootIfNeeded()
            val cur = _uiState.value
            val ctx = sessionService.getOrCreateDayContext(
                date = LocalDate.now().toString(),
                timezone = ZoneId.systemDefault().id,
                format = cur.selectedMode.wireCaptureFormat,
                schedule = cur.captureSchedule.wireValue,
            )
            applyTogetherSessionIfNewer(ctx)
            syncTogetherSessionPhotos(ctx)
        } catch (ex: ApiException.HttpStatus) {
            if (ex.statusCode == 409) {
                runCatching { pairingService.fetchStatus() }.getOrNull()?.let { latest ->
                    applyPairingStatus(latest, _uiState.value.currentUserId)
                }
            }
            _uiState.update { it.copy(errorMessage = ex.message) }
        } catch (ex: Exception) {
            _uiState.update { it.copy(errorMessage = ex.message) }
        } finally {
            _uiState.update { it.copy(isBusy = false) }
        }
    }

    suspend fun resetMyTogetherShutter(dayKey: String) {
        if (identityManager.currentSession() == null) return
        val cached = _uiState.value.togetherSession?.takeIf { it.sessionDate == dayKey }
        try {
            identityManager.validAccessToken()
            val session = cached
                ?: sessionService.fetchCurrentTogether(dayKey)
                ?: sessionService.getOrCreateDayContext(
                    date = dayKey,
                    timezone = java.util.TimeZone.getDefault().id,
                    format = _uiState.value.effectiveCaptureFormat.wireCaptureFormat,
                    schedule = _uiState.value.captureSchedule.wireValue,
                )
            val resetOpId = UUID.randomUUID().toString().lowercase()
            val updated = try {
                sessionService.resetTogetherShutter(
                    sessionId = session.sessionId,
                    operationId = resetOpId,
                    expectedRevision = session.revision,
                )
            } catch (ex: ApiException.HttpStatus) {
                if (ex.statusCode != 409) throw ex
                val latest = sessionService.fetchCurrentTogether(dayKey) ?: throw ex
                if (latest.myStatus?.shutterConsumed == false) {
                    latest
                } else {
                    sessionService.resetTogetherShutter(
                        sessionId = latest.sessionId,
                        operationId = UUID.randomUUID().toString().lowercase(),
                        expectedRevision = latest.revision,
                    )
                }
            }
            savePendingOps(loadPendingOps().filterNot { it.sessionId == session.sessionId })
            saveShutterSyncRecord(
                TogetherShutterSyncRecord(
                    dayKey = dayKey,
                    sessionId = session.sessionId,
                    phase = TogetherShutterSyncPhase.UNCONSUMED,
                    needsSync = false,
                    updatedAtEpochMillis = System.currentTimeMillis(),
                ),
            )
            syncQueue.removeTasks(session.sessionId)
            saveStagedCaptures(loadStagedCaptures().filterNot { it.sessionId == session.sessionId })
            TogetherArtworkComposer.clearManifest(appContext, session.sessionId, dayKey)
            val remainingTasks = syncQueue.allTasks()
            _uiState.update {
                it.copy(
                    composedManifest = null,
                    syncTasks = remainingTasks,
                    statusBanner = null,
                    sharedArtworks = it.sharedArtworks.filterNot { art -> art.sessionId == session.sessionId },
                )
            }
            applyTogetherSessionIfNewer(updated)
            syncTogetherSessionPhotos(updated)
        } catch (ex: Exception) {
            if (ex is ApiException.HttpStatus && ex.statusCode in 400..499 && ex.statusCode !in listOf(401, 408, 429)) {
                throw ex
            }
            val pid = _uiState.value.pairingStatus?.pairingId
            val uid = _uiState.value.currentUserId
            if (cached != null && !pid.isNullOrBlank() && !uid.isNullOrBlank()) {
                enqueuePendingOp(
                    TogetherPendingOp(
                        operationId = UUID.randomUUID().toString().lowercase(),
                        operationType = TogetherPendingOpType.RESET_SHUTTER,
                        pairingId = pid,
                        sessionId = cached.sessionId,
                        userId = uid,
                        dayKey = dayKey,
                        expectedRevision = cached.revision,
                        createdAtEpochMillis = System.currentTimeMillis(),
                    ),
                )
                syncQueue.removeTasks(cached.sessionId)
                saveStagedCaptures(loadStagedCaptures().filterNot { it.sessionId == cached.sessionId })
                TogetherArtworkComposer.clearManifest(appContext, cached.sessionId, dayKey)
                val remainingTasks = syncQueue.allTasks()
                _uiState.update {
                    it.copy(
                        composedManifest = null,
                        syncTasks = remainingTasks,
                        statusBanner = null,
                        sharedArtworks = it.sharedArtworks.filterNot { art -> art.sessionId == cached.sessionId },
                    )
                }
            }
            saveShutterSyncRecord(
                TogetherShutterSyncRecord(
                    dayKey = dayKey,
                    sessionId = cached?.sessionId,
                    phase = TogetherShutterSyncPhase.WITHDRAWN,
                    needsSync = true,
                    updatedAtEpochMillis = System.currentTimeMillis(),
                ),
            )
            return
        }
    }

    suspend fun resetTogetherPrompt(dayKey: String) {
        if (!_uiState.value.isPaired) return
        identityManager.validAccessToken()
        val session = _uiState.value.togetherSession?.takeIf { it.sessionDate == dayKey }
            ?: sessionService.fetchCurrentTogether(dayKey)
            ?: throw IllegalStateException("未找到今日共同摄影会话。")
        val remotePhotos = runCatching { photoSyncService.listSessionPhotos(session.sessionId) }
            .getOrDefault(_uiState.value.sessionPhotos)
        if (session.userAShotAt != null || session.userBShotAt != null || remotePhotos.isNotEmpty()) {
            throw IllegalStateException("需双方快门均重置后，才可重置今日共同主题。")
        }
        val updated = sessionService.resetTogetherPrompt(session.sessionId)
        eventTracker.markLocalPromptReset(updated.sessionId, updated.revision)
        TogetherArtworkComposer.clearManifest(appContext, session.sessionId, dayKey)
        _uiState.update { it.copy(composedManifest = null, statusBanner = null) }
        applyTogetherSessionIfNewer(updated)
    }

    suspend fun confirmFirstWins(choiceId: String?) {
        val session = _uiState.value.togetherSession ?: return
        _uiState.update { it.copy(isBusy = true, errorMessage = null) }
        try {
            identityManager.validAccessToken()
            val cur = _uiState.value
            val chosenMode = cur.effectiveCaptureFormat
            val updated = sessionService.confirmFirstWins(
                sessionId = session.sessionId,
                choiceId = choiceId,
                format = chosenMode.wireCaptureFormat,
                schedule = CaptureSchedule.SAME_DAY.wireValue,
                expectedRevision = session.revision,
                idempotencyKey = "confirm-${session.sessionId}-${choiceId ?: "auto"}",
            )
            if (!updated.alreadyConfirmed) {
                eventTracker.markLocalPromptConfirm(updated.sessionId, updated.revision)
            }
            applyTogetherSessionIfNewer(updated)
        } catch (ex: Exception) {
            _uiState.update { it.copy(errorMessage = ex.message) }
        } finally {
            _uiState.update { it.copy(isBusy = false) }
        }
    }

    suspend fun lockCaptureFormatForFirstShotIfNeeded() {
        val state = _uiState.value
        val session = state.togetherSession ?: return
        if (!state.isPaired || session.captureFormatLocked) return
        identityManager.validAccessToken()
        val updated = sessionService.confirmFirstWins(
            sessionId = session.sessionId,
            choiceId = null,
            format = state.effectiveCaptureFormat.wireCaptureFormat,
            schedule = CaptureSchedule.SAME_DAY.wireValue,
            expectedRevision = session.revision,
            idempotencyKey = "lockfmt-${session.sessionId}",
        )
        applyTogetherSessionIfNewer(updated)
    }

    suspend fun updateTogetherInspirationMode(mode: TogetherInspirationMode) {
        _uiState.update { it.copy(isBusy = true, errorMessage = null) }
        try {
            identityManager.validAccessToken()
            val pref = sessionService.updatePreferences(mode.wireValue)
            _uiState.update { it.copy(togetherPreferences = pref, togetherInspirationMode = mode) }
        } catch (ex: Exception) {
            _uiState.update { it.copy(errorMessage = ex.message) }
        } finally {
            _uiState.update { it.copy(isBusy = false) }
        }
    }

    fun currentAssignment(): ResolvedPromptAssignment? {
        val state = _uiState.value
        val ts = state.togetherSession ?: return null
        val resolved = ts.myResolvedPrompt ?: return null
        val sched = CaptureSchedule.entries.firstOrNull { it.wireValue == ts.captureSchedule } ?: state.captureSchedule
        return PromptAssignmentResolver.resolve(
            candidate = resolved,
            schedule = sched,
            userAId = ts.userAId,
            userBId = ts.userBId,
            currentUserId = state.currentUserId,
            roleTurn = ts.roleTurn.ifBlank { state.togetherPreferences?.roleTurn ?: "A" },
        )
    }

    fun selectSelectionMode(mode: TogetherSelectionMode) {
        if (_uiState.value.selectedMode == TogetherCaptureMode.SAME_PROMPT && mode == TogetherSelectionMode.PICK_FOR_PARTNER) return
        _uiState.update { it.copy(selectionMode = mode) }
    }

    fun availableSelectionModes(): List<TogetherSelectionMode> =
        if (_uiState.value.selectedMode == TogetherCaptureMode.TWO_HALVES) {
            listOf(TogetherSelectionMode.THREE_CHOICE, TogetherSelectionMode.RANDOM, TogetherSelectionMode.FREE, TogetherSelectionMode.PICK_FOR_PARTNER)
        } else {
            listOf(TogetherSelectionMode.THREE_CHOICE, TogetherSelectionMode.RANDOM, TogetherSelectionMode.FREE)
        }

    fun eligibilityBanner(localEligible: Boolean): TogetherEligibilityBanner {
        if (!localEligible) return TogetherEligibilityBanner.START_TOMORROW
        return when (_uiState.value.togetherSession?.eligibilitySummary) {
            "ready_today" -> TogetherEligibilityBanner.START_TODAY
            "schedule_next_day" -> TogetherEligibilityBanner.START_TOMORROW
            else -> TogetherEligibilityBanner.WAITING_CONFIRMATION
        }
    }

    fun applyTogetherSessionIfNewer(incoming: TogetherSessionPayload) {
        val state = _uiState.value
        if (!state.isPaired) return
        val activePairing = state.pairingStatus?.pairingId ?: return
        if (incoming.pairingId != activePairing) return
        val today = LocalDate.now().toString()
        if (incoming.sessionDate < today && incoming.captureSchedule != "acrossDays") {
            if (state.togetherSession != null && state.togetherSession.sessionDate < today) {
                _uiState.update { it.copy(togetherSession = null) }
            }
            return
        }
        val current = state.togetherSession
        if (current != null && current.sessionId == incoming.sessionId && incoming.revision < current.revision) return
        val myId = _uiState.value.currentUserId
        val isA = incoming.userAId == myId
        val partnerShotBefore = if (isA) current?.userBShotAt != null else current?.userAShotAt != null
        val partnerShotNow = if (isA) incoming.userBShotAt != null else incoming.userAShotAt != null
        val lockedFormatNow = incoming.captureFormatLocked
        val lockedFormatBefore = current?.captureFormatLocked == true
        val lockedMode = modeFromWire(incoming.confirmedCaptureFormat ?: incoming.captureFormat)
        val modeLabel = if (lockedMode == TogetherCaptureMode.SAME_PROMPT) "单幅" else lockedMode.title
        val promptResetNow = lockedFormatBefore && !lockedFormatNow
        if (promptResetNow) {
            downloadedPartnerPhotoId = null
            TogetherArtworkComposer.clearManifest(appContext, incoming.sessionId, incoming.sessionDate)
        }
        val events = eventTracker.evaluateSessionTransition(
            previous = current,
            incoming = incoming,
            myUserId = myId.orEmpty(),
            persistedPartnerShot = false,
            isInitialHydration = !hasHydratedSessionState,
        )
        hasHydratedSessionState = true
        if (events.isNotEmpty()) {
            enqueuePartnerEvents(events)
        }
        val newBanner = events.lastOrNull()?.message ?: if (promptResetNow) null else state.statusBanner
        prefs.edit().putString("cached_together_session_json", json.encodeToString(incoming)).apply()
        _uiState.update {
            it.copy(
                togetherSession = incoming,
                selectedMode = when {
                    lockedFormatNow -> lockedMode
                    promptResetNow -> TogetherCaptureMode.SAME_PROMPT
                    else -> it.selectedMode
                },
                composedManifest = if (promptResetNow) null else it.composedManifest,
                partnerPhotoBytes = if (promptResetNow) null else it.partnerPhotoBytes,
                partnerDisplayBitmap = if (promptResetNow) null else it.partnerDisplayBitmap,
                sessionPhotos = if (promptResetNow) emptyList() else it.sessionPhotos,
                statusBanner = newBanner,
            )
        }
    }

    suspend fun startOrJoinTogetherSession(localEligible: Boolean, scheduleNextDayIfIneligible: Boolean = true) {
        _uiState.update { it.copy(isBusy = true, errorMessage = null) }
        try {
            identityManager.validAccessToken()
            val sched = if (localEligible) "today" else if (scheduleNextDayIfIneligible) "next_day" else "today"
            val dateKey = if (localEligible) LocalDate.now().toString() else LocalDate.now().plusDays(1).toString()
            val mode = _uiState.value.selectedMode
            val sel = if (mode == TogetherCaptureMode.SAME_PROMPT && _uiState.value.selectionMode == TogetherSelectionMode.PICK_FOR_PARTNER) {
                TogetherSelectionMode.THREE_CHOICE
            } else {
                _uiState.value.selectionMode
            }
            val res = sessionService.createTogetherSession(
                sessionDate = dateKey,
                timezone = ZoneId.systemDefault().id,
                captureFormat = mode.wireCaptureFormat,
                selectionMode = sel.wireValue,
                scheduleKind = sched,
                eligible = localEligible,
            )
            applyTogetherSessionIfNewer(res)
            runCatching { sessionService.getCadence() }.getOrNull()?.let { cad ->
                _uiState.update { it.copy(cadenceState = cad) }
            }
        } catch (ex: Exception) {
            _uiState.update { it.copy(errorMessage = ex.message) }
        } finally {
            _uiState.update { it.copy(isBusy = false) }
        }
    }

    suspend fun submitTogetherChoice(choiceId: String) {
        val session = _uiState.value.togetherSession ?: return
        _uiState.update { it.copy(isBusy = true, errorMessage = null) }
        try {
            identityManager.validAccessToken()
            val updated = sessionService.submitSelection(session.sessionId, choiceId, session.revision)
            applyTogetherSessionIfNewer(updated)
        } catch (ex: Exception) {
            _uiState.update { it.copy(errorMessage = ex.message) }
        } finally {
            _uiState.update { it.copy(isBusy = false) }
        }
    }

    suspend fun cancelTogetherSession() {
        val session = _uiState.value.togetherSession ?: return
        _uiState.update { it.copy(isBusy = true, errorMessage = null) }
        try {
            identityManager.validAccessToken()
            val updated = sessionService.cancelTogetherSession(session.sessionId)
            applyTogetherSessionIfNewer(updated)
        } catch (ex: Exception) {
            _uiState.update { it.copy(errorMessage = ex.message) }
        } finally {
            _uiState.update { it.copy(isBusy = false) }
        }
    }

    suspend fun withdrawTogetherSession() {
        val session = _uiState.value.togetherSession ?: return
        _uiState.update { it.copy(isBusy = true, errorMessage = null) }
        try {
            identityManager.validAccessToken()
            val updated = sessionService.withdrawTogetherSession(session.sessionId)
            applyTogetherSessionIfNewer(updated)
        } catch (ex: Exception) {
            _uiState.update { it.copy(errorMessage = ex.message) }
        } finally {
            _uiState.update { it.copy(isBusy = false) }
        }
    }

    suspend fun proposeOrConfirmCadence(mode: TogetherCadenceMode, weekday: Int? = null, confirm: Boolean = false) {
        _uiState.update { it.copy(isBusy = true, errorMessage = null) }
        try {
            identityManager.validAccessToken()
            val updated = sessionService.updateCadence(mode.wireValue, weekday, confirm)
            _uiState.update { it.copy(cadenceState = updated) }
        } catch (ex: Exception) {
            _uiState.update { it.copy(errorMessage = ex.message) }
        } finally {
            _uiState.update { it.copy(isBusy = false) }
        }
    }

    companion object {
        fun modeFromWire(raw: String): TogetherCaptureMode = when (raw) {
            "halfFrame" -> TogetherCaptureMode.TWO_HALVES
            "doubleExposure" -> TogetherCaptureMode.DOUBLE_EXPOSURE
            else -> TogetherCaptureMode.SAME_PROMPT
        }

        fun isLocallyEligibleToday(
            hasShotToday: Boolean,
            hasConfirmedPersonalPrompt: Boolean,
            hasActiveAcrossTimeWork: Boolean,
        ): Boolean = !hasShotToday && !hasConfirmedPersonalPrompt && !hasActiveAcrossTimeWork
    }

    fun setTogetherScope(enabled: Boolean) {
        _uiState.update { it.copy(isTogetherScope = enabled) }
    }

    fun updateDisplayName(name: String) {
        val clean = app.luminous.core.auth.DisplayNameResolver.sanitizeNickname(name)
        coordinatorScope.launch {
            val cur = _uiState.value.userProfile
            updateProfile(
                nickname = clean,
                birthdayYear = cur.birthdayYear,
                birthdayMonth = cur.birthdayMonth,
                birthdayDay = cur.birthdayDay,
                shareBirthday = cur.shareBirthday,
            )
        }
    }

    suspend fun updateProfile(
        nickname: String?,
        birthdayYear: Int? = null,
        birthdayMonth: Int?,
        birthdayDay: Int?,
        shareBirthday: Boolean,
    ) {
        val cleanName = app.luminous.core.auth.DisplayNameResolver.sanitizeNickname(nickname)
        val validBirthday = birthdayMonth != null && birthdayDay != null &&
            app.luminous.core.auth.DisplayNameResolver.isValidBirthday(birthdayMonth, birthdayDay, birthdayYear)
        val nextYear = if (validBirthday) birthdayYear else null
        val nextMonth = if (validBirthday) birthdayMonth else null
        val nextDay = if (validBirthday) birthdayDay else null
        val nextShare = if (validBirthday) (shareBirthday && _uiState.value.isPaired) else false

        val cur = _uiState.value.userProfile
        val updated = app.luminous.core.auth.UserProfile(
            nickname = cleanName,
            birthdayYear = nextYear,
            birthdayMonth = nextMonth,
            birthdayDay = nextDay,
            shareBirthday = nextShare,
            revision = cur.revision,
            updatedAt = cur.updatedAt,
        )
        prefs.edit()
            .putString("user_profile_json", json.encodeToString(updated))
            .putBoolean("pending_profile_sync", true)
            .apply()
        identityManager.updateDisplayName(cleanName ?: "")
        _uiState.update {
            it.copy(
                userProfile = updated,
                displayName = identityManager.displayName(),
            )
        }
        syncPendingProfileIfNeeded()
    }

    suspend fun syncPendingProfileIfNeeded() {
        if (!prefs.getBoolean("pending_profile_sync", false)) return
        val token = runCatching { identityManager.validAccessToken() }.getOrNull() ?: return
        val cur = _uiState.value.userProfile
        val payload = kotlinx.serialization.json.buildJsonObject {
            put("nickname", cur.nickname?.let { kotlinx.serialization.json.JsonPrimitive(it) } ?: kotlinx.serialization.json.JsonNull)
            put("birthdayYear", cur.birthdayYear?.let { kotlinx.serialization.json.JsonPrimitive(it) } ?: kotlinx.serialization.json.JsonNull)
            put("birthdayMonth", cur.birthdayMonth?.let { kotlinx.serialization.json.JsonPrimitive(it) } ?: kotlinx.serialization.json.JsonNull)
            put("birthdayDay", cur.birthdayDay?.let { kotlinx.serialization.json.JsonPrimitive(it) } ?: kotlinx.serialization.json.JsonNull)
            put("shareBirthday", kotlinx.serialization.json.JsonPrimitive(cur.shareBirthday))
            if (cur.revision > 0L) {
                put("expectedRevision", kotlinx.serialization.json.JsonPrimitive(cur.revision))
            }
        }.toString()
        val endpoint = app.luminous.core.network.ApiEndpoint(
            path = "/api/v1/profile",
            method = app.luminous.core.network.HttpMethod.PATCH,
            bodyJson = payload,
            bearerToken = token,
        )
        runCatching {
            apiClient.send<app.luminous.core.network.ApiEnvelope<app.luminous.core.auth.UserProfile>>(endpoint).value.data
        }.onSuccess { serverProfile ->
            prefs.edit()
                .putString("user_profile_json", json.encodeToString(serverProfile))
                .putBoolean("pending_profile_sync", false)
                .apply()
            _uiState.update { it.copy(userProfile = serverProfile) }
        }
    }

    suspend fun fetchProfile() {
        syncPendingProfileIfNeeded()
        val token = runCatching { identityManager.validAccessToken() }.getOrNull() ?: return
        val endpoint = app.luminous.core.network.ApiEndpoint(
            path = "/api/v1/profile",
            method = app.luminous.core.network.HttpMethod.GET,
            bearerToken = token,
        )
        runCatching {
            apiClient.send<app.luminous.core.network.ApiEnvelope<app.luminous.core.auth.UserProfile>>(endpoint).value.data
        }.onSuccess { serverProfile ->
            if (!prefs.getBoolean("pending_profile_sync", false)) {
                prefs.edit().putString("user_profile_json", json.encodeToString(serverProfile)).apply()
                serverProfile.nickname?.let { identityManager.updateDisplayName(it) }
                _uiState.update {
                    it.copy(
                        userProfile = serverProfile,
                        displayName = identityManager.displayName(),
                    )
                }
            }
        }
    }

    fun savePrivacySettings(updated: TogetherPrivacySettings) {
        prefs.edit().putString("privacy_settings_json", json.encodeToString(updated)).apply()
        _uiState.update { it.copy(privacySettings = updated) }
    }

    suspend fun toggleSharedReminder(enabled: Boolean, fcmToken: String? = null) {
        if (enabled) {
            PushNotificationManager.grantPrivacyAndInit(appContext)
            val granted = PushNotificationManager.refreshPermissionStatus(appContext)
            val next = _uiState.value.privacySettings.copy(sharedReminderEnabled = granted)
            savePrivacySettings(next)
            if (!granted) {
                _uiState.update { it.copy(errorMessage = "系统通知权限未开启，请在系统设置中允许通知。") }
                return
            }
            if (!fcmToken.isNullOrBlank()) {
                PushNotificationManager.onRegistrationIdReceived(appContext, fcmToken)
            } else {
                PushNotificationManager.syncRegistrationIfEnabled(appContext, force = true)
            }
            val regState = PushNotificationManager.registrationState.value
            if (regState is app.luminous.core.together.AndroidPushRegState.Failed) {
                _uiState.update { it.copy(errorMessage = "推送注册失败：${regState.reason}") }
            } else {
                _uiState.update { it.copy(errorMessage = null) }
            }
        } else {
            val next = _uiState.value.privacySettings.copy(sharedReminderEnabled = false)
            savePrivacySettings(next)
            PushNotificationManager.disableRemoteRegistration(appContext)
        }
    }

    suspend fun refreshOnForeground() {
        if (identityManager.currentSession() == null) return
        PushNotificationManager.syncRegistrationIfEnabled(appContext)
        refreshAll()
    }

    suspend fun enableBetweenUsAndRefresh() {
        _uiState.update { it.copy(isBusy = true, errorMessage = null) }
        try {
            val auth = identityManager.ensureAuthenticated()
            _uiState.update { it.copy(currentUserId = auth.userId, displayName = identityManager.displayName()) }
            refreshAll()
        } catch (ex: Exception) {
            _uiState.update {
                it.copy(
                    errorMessage = ex.message,
                    relationshipState = if (it.relationshipState == BetweenUsRelationshipState.UNREGISTERED) {
                        BetweenUsRelationshipState.RECOVERABLE_ERROR
                    } else {
                        it.relationshipState
                    },
                )
            }
        } finally {
            _uiState.update { it.copy(isBusy = false) }
        }
    }

    suspend fun refreshAll() {
        try {
            val auth = identityManager.ensureAuthenticated()
            fetchProfile()
            val status = pairingService.fetchStatus()
            applyPairingStatus(status, auth.userId)
            if (status.status == "active") {
                retryPendingResetIfNeeded()
                retryPendingShootIfNeeded()
                val today = LocalDate.now().toString()
                val session = sessionService.fetchCurrent(today)
                val photos = if (session != null) {
                    runCatching { photoSyncService.listSessionPhotos(session.sessionId) }.getOrDefault(emptyList())
                } else {
                    emptyList()
                }
                val tasks = if (session != null) {
                    val key = sessionSymmetricKey(session.sessionId, session.pairingId)
                    syncQueue.processPending(photoSyncService, key)
                } else {
                    syncQueue.allTasks()
                }
                val artworks = runCatching { albumService.syncArtworks(null, 50).items }.getOrDefault(emptyList())
                val pref = runCatching { sessionService.getPreferences() }.getOrNull()
                val curState = _uiState.value
                val togetherSess = runCatching {
                    sessionService.getOrCreateDayContext(
                        date = today,
                        timezone = ZoneId.systemDefault().id,
                        format = curState.selectedMode.wireCaptureFormat,
                        schedule = curState.captureSchedule.wireValue,
                    )
                }.getOrNull() ?: runCatching { sessionService.fetchCurrentTogether(today) }.getOrNull()
                _uiState.update {
                    it.copy(
                        currentSession = session,
                        sessionPhotos = photos,
                        syncTasks = tasks,
                        sharedArtworks = artworks,
                        togetherPreferences = pref ?: it.togetherPreferences,
                        togetherInspirationMode = TogetherInspirationMode.CHOOSE_ONE_OF_THREE,
                        errorMessage = null,
                    )
                }
                if (togetherSess != null) {
                    applyTogetherSessionIfNewer(togetherSess)
                    syncTogetherSessionPhotos(togetherSess)
                }
            } else {
                _uiState.update {
                    it.copy(
                        currentSession = null,
                        sessionPhotos = emptyList(),
                        syncTasks = syncQueue.allTasks(),
                    )
                }
            }
        } catch (ex: ApiException) {
            val msg = when (ex) {
                is ApiException.Offline, is ApiException.Timeout, is ApiException.TlsError, is ApiException.Transport ->
                    "当前离线，已保留本地状态"
                else -> ex.message
            }
            _uiState.update { it.copy(errorMessage = msg) }
        } catch (ex: Exception) {
            _uiState.update { it.copy(errorMessage = ex.message) }
        }
    }

    suspend fun createInvitation() {
        _uiState.update {
            it.copy(isBusy = true, errorMessage = null, relationshipState = BetweenUsRelationshipState.CREATING_INVITATION)
        }
        try {
            val auth = identityManager.ensureAuthenticated()
            val invite = pairingService.createInvite()
            applyPairingStatus(invite, auth.userId)
        } catch (ex: Exception) {
            _uiState.update {
                it.copy(errorMessage = ex.message, relationshipState = BetweenUsRelationshipState.UNPAIRED)
            }
        } finally {
            _uiState.update { it.copy(isBusy = false) }
        }
    }

    suspend fun acceptInvitation(codeOrQr: String): Boolean {
        _uiState.update { it.copy(isBusy = true, errorMessage = null) }
        return try {
            val auth = identityManager.ensureAuthenticated()
            val joined = pairingService.join(codeOrQr)
            joined.pairingId?.let { eventTracker.markLocalPairingEstablished(it) }
            applyPairingStatus(joined, auth.userId)
            refreshAll()
            joined.status == "active"
        } catch (ex: Exception) {
            _uiState.update { it.copy(errorMessage = ex.message) }
            false
        } finally {
            _uiState.update { it.copy(isBusy = false) }
        }
    }

    suspend fun dissolvePairing(): Boolean {
        _uiState.update {
            it.copy(isBusy = true, errorMessage = null, relationshipState = BetweenUsRelationshipState.UNPAIRING)
        }
        return try {
            identityManager.validAccessToken()
            val prevPid = _uiState.value.pairingStatus?.pairingId
            val dissolved = pairingService.dissolve()
            (dissolved.pairingId ?: prevPid)?.let { eventTracker.markLocalPairingDissolved(it) }
            syncQueue.cancelActiveTasks()
            downloadedPartnerPhotoId = null
            applyPairingStatus(dissolved, _uiState.value.currentUserId)
            _uiState.update {
                it.copy(
                    currentSession = null,
                    togetherSession = null,
                    partnerPhotoBytes = null,
                    partnerDisplayBitmap = null,
                    sessionPhotos = emptyList(),
                    statusBanner = null,
                    syncTasks = syncQueue.allTasks(),
                )
            }
            true
        } catch (ex: Exception) {
            _uiState.update {
                it.copy(
                    relationshipState = BetweenUsRelationshipState.PAIRED,
                    errorMessage = "解除绑定未能完成：${ex.message}",
                )
            }
            false
        } finally {
            _uiState.update { it.copy(isBusy = false) }
        }
    }

    suspend fun ensureTodaySession(
        promptId: String,
        promptTitle: String,
        promptType: String,
        sharedSeed: Long,
    ): SharedSessionPayload {
        val auth = identityManager.ensureAuthenticated()
        val today = LocalDate.now().toString()
        val existing = sessionService.fetchCurrent(today)
        if (existing != null) {
            val session = if (existing.status == "waiting_partner" && existing.initiatorUserId != auth.userId) {
                sessionService.joinSession(existing.sessionId, ZoneId.systemDefault().id)
            } else {
                existing
            }
            _uiState.update { it.copy(currentSession = session) }
            return session
        }
        val created = sessionService.createSession(
            sessionDate = today,
            timezone = ZoneId.systemDefault().id,
            promptId = promptId,
            promptTitle = promptTitle,
            promptType = promptType,
            captureFormat = _uiState.value.selectedMode.wireCaptureFormat,
            sharedSeed = sharedSeed,
        )
        _uiState.update { it.copy(currentSession = created) }
        return created
    }

    suspend fun recordLocalTogetherShot(
        session: SharedSessionPayload,
        localCaptureId: String,
        sanitizedJpeg: ByteArray,
        revealDelaySeconds: Int?,
    ) {
        val uid = _uiState.value.currentUserId
        val slot = if (session.captureFormat == "halfFrame") {
            if (session.initiatorUserId == uid) "left" else "right"
        } else {
            null
        }
        syncQueue.enqueue(
            sessionId = session.sessionId,
            pairingId = session.pairingId,
            uploaderUserId = uid,
            localCaptureId = localCaptureId,
            sanitizedJpeg = sanitizedJpeg,
            halfFrameSlot = slot,
            revealDelaySeconds = revealDelaySeconds,
        )
        runCatching {
            val updated = sessionService.recordShot(session.sessionId, LocalDate.now().toString())
            _uiState.update { it.copy(currentSession = updated) }
        }
        val key = sessionSymmetricKey(session.sessionId, session.pairingId)
        val tasks = syncQueue.processPending(photoSyncService, key)
        val photos = runCatching { photoSyncService.listSessionPhotos(session.sessionId) }.getOrDefault(_uiState.value.sessionPhotos)
        _uiState.update { it.copy(syncTasks = tasks, sessionPhotos = photos) }
    }

    fun canShootTogether(dayKey: String): Boolean {
        val state = _uiState.value
        val ts = state.togetherSession ?: return false
        if (!state.isPaired || ts.sessionDate != dayKey) return false
        if (ts.status == "expired" || ts.status == "cancelled") return false
        val myIsA = ts.userAId == state.currentUserId
        val myShotAt = if (myIsA) ts.userAShotAt else ts.userBShotAt
        val syncRec = state.shutterSyncRecord?.takeIf { it.dayKey == dayKey }
        if (syncRec?.needsSync == true && syncRec.phase == TogetherShutterSyncPhase.WITHDRAWN) {
            // Locally withdrawn and waiting to sync with server; allow local re-shoot.
        } else if (syncRec?.needsSync == true && syncRec.phase == TogetherShutterSyncPhase.CONSUMED) {
            return false
        } else {
            val pendingResetMatches = prefs.getString("pending_reset_session_id", null) == ts.sessionId
            val pendingShootMatches = prefs.getString("pending_shoot_session_id", null) == ts.sessionId
            if (myShotAt != null && (!pendingResetMatches || pendingShootMatches)) return false
        }
        if (ts.selectionMode == "chooseOneOfThree" && ts.selectionLockedAt == null) return false
        return true
    }

    fun makeCaptureContextSnapshot(
        dayKey: String,
        capturedAtEpochMillis: Long,
        personalRevealAtEpochMillis: Long,
    ): CaptureContextSnapshot? {
        val state = _uiState.value
        val ts = state.togetherSession ?: return null
        if (!state.isPaired || ts.sessionDate != dayKey) return null
        val resolved = ts.myResolvedPrompt ?: return null
        val assignment = currentAssignment()
        val myIsA = ts.userAId == state.currentUserId
        val myAssign = ts.assignments.firstOrNull { it.userId == state.currentUserId }
        val idx = myAssign?.assignmentIndex ?: if (myIsA) 0 else 1
        return CaptureContextSnapshot(
            schemaVersion = 1,
            dayKey = dayKey,
            scope = "together",
            promptId = resolved.promptId,
            promptTitle = resolved.promptTitle,
            englishTitle = resolved.englishTitle,
            promptType = resolved.promptType,
            catalogVersion = resolved.catalogVersion,
            visualSeed = resolved.visualSeed,
            firstPrompt = resolved.firstPrompt,
            secondPrompt = resolved.secondPrompt,
            colorHexA = resolved.colorHexA,
            colorHexB = resolved.colorHexB,
            captureFormat = ts.captureFormat,
            captureSchedule = ts.captureSchedule,
            inspirationMode = ts.selectionMode,
            pairingId = ts.pairingId,
            sessionId = ts.sessionId,
            assignmentIndex = idx,
            assignedPrompt = assignment?.myPrompt ?: resolved.promptTitle,
            assignedColor = assignment?.myColorHex ?: resolved.colorHexA,
            frameIndex = myAssign?.frameIndex ?: idx,
            exposureIndex = myAssign?.exposureIndex ?: idx,
            capturedAtEpochMillis = capturedAtEpochMillis,
            personalRevealAtEpochMillis = personalRevealAtEpochMillis,
        )
    }

    @kotlinx.serialization.Serializable
    private data class TogetherStagedCapture(
        val sessionId: String,
        val pairingId: String,
        val uploaderUserId: String? = null,
        val assignmentIndex: Int? = null,
        val captureFormat: String,
        val localCaptureId: String,
        val originalImageName: String,
        val halfFrameSlot: String? = null,
        val revealDelaySeconds: Int? = null,
        val renderMeta: String? = null,
        val dayKey: String,
        val expectedRevision: Long? = null,
        val createdAtEpochMillis: Long,
    )

    private var backgroundSyncJob: kotlinx.coroutines.Job? = null

    private fun loadStagedCaptures(): List<TogetherStagedCapture> {
        val raw = prefs.getString("staged_captures_json", null) ?: return emptyList()
        return runCatching { json.decodeFromString<List<TogetherStagedCapture>>(raw) }.getOrDefault(emptyList())
    }

    private fun saveStagedCaptures(items: List<TogetherStagedCapture>) {
        if (items.isEmpty()) {
            prefs.edit().remove("staged_captures_json").apply()
        } else {
            prefs.edit().putString("staged_captures_json", json.encodeToString(items)).apply()
        }
    }

    fun stageLocalTogetherCapture(
        sessionId: String,
        pairingId: String,
        assignmentIndex: Int?,
        captureFormat: String,
        localCaptureId: String,
        originalImageName: String,
        revealDelaySeconds: Int?,
        renderMeta: String? = null,
    ) {
        val slot = if (captureFormat == "halfFrame") {
            if (assignmentIndex == 0) "left" else "right"
        } else {
            null
        }
        val dayKey = _uiState.value.togetherSession?.sessionDate ?: LocalDate.now().toString()
        val nowMillis = System.currentTimeMillis()
        val staged = loadStagedCaptures()
            .filterNot { it.sessionId == sessionId && it.localCaptureId == localCaptureId }
            .toMutableList()
        staged.add(
            TogetherStagedCapture(
                sessionId = sessionId,
                pairingId = pairingId,
                uploaderUserId = _uiState.value.currentUserId,
                assignmentIndex = assignmentIndex,
                captureFormat = captureFormat,
                localCaptureId = localCaptureId,
                originalImageName = originalImageName,
                halfFrameSlot = slot,
                revealDelaySeconds = revealDelaySeconds,
                renderMeta = renderMeta,
                dayKey = dayKey,
                expectedRevision = _uiState.value.togetherSession?.revision,
                createdAtEpochMillis = nowMillis,
            ),
        )
        saveStagedCaptures(staged)

        val uid = _uiState.value.currentUserId
        if (!uid.isNullOrBlank()) {
            enqueuePendingOp(
                TogetherPendingOp(
                    operationId = localCaptureId.ifBlank { UUID.randomUUID().toString().lowercase() },
                    operationType = TogetherPendingOpType.SHOOT,
                    pairingId = pairingId,
                    sessionId = sessionId,
                    userId = uid,
                    dayKey = dayKey,
                    expectedRevision = _uiState.value.togetherSession?.revision,
                    captureFormat = captureFormat,
                    captureFailed = false,
                    createdAtEpochMillis = nowMillis,
                ),
            )
        }
        saveShutterSyncRecord(
            TogetherShutterSyncRecord(
                dayKey = dayKey,
                sessionId = sessionId,
                phase = TogetherShutterSyncPhase.CONSUMED,
                needsSync = true,
                updatedAtEpochMillis = nowMillis,
            ),
        )
    }

    fun kickoffBackgroundTogetherSync(photoStorage: app.luminous.core.storage.PhotoStorageService? = null) {
        backgroundSyncJob?.cancel()
        backgroundSyncJob = coordinatorScope.launch(kotlinx.coroutines.Dispatchers.Default) {
            processStagedCapturesIfNeeded(photoStorage)
            runCatching { identityManager.validAccessToken() }
            retryPendingResetIfNeeded()
            retryPendingShootIfNeeded()
            val ts = _uiState.value.togetherSession
            if (ts != null) {
                syncTogetherSessionPhotos(ts)
            }
        }
    }

    private suspend fun processStagedCapturesIfNeeded(photoStorage: app.luminous.core.storage.PhotoStorageService? = null) {
        val staged = loadStagedCaptures()
        if (staged.isEmpty()) return
        val storage = photoStorage ?: app.luminous.core.storage.PhotoStorageService(java.io.File(appContext.filesDir, "luminous_photos"))
        for (item in staged) {
            val stillValid = loadStagedCaptures().any {
                it.sessionId == item.sessionId && it.localCaptureId == item.localCaptureId
            }
            if (!stillValid) continue
            val rawBytes = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                runCatching { storage.readOriginal(item.originalImageName) }.getOrNull()
            } ?: continue
            val processed = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Default) {
                app.luminous.core.together.SharedPhotoUploadProcessor.process(rawBytes, item.captureFormat)
            }
            kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                TogetherArtworkComposer.saveMySharedUpload(appContext, item.sessionId, processed.jpegBytes)
            }
            syncQueue.enqueue(
                sessionId = item.sessionId,
                pairingId = item.pairingId,
                uploaderUserId = item.uploaderUserId,
                assignmentIndex = item.assignmentIndex,
                localCaptureId = item.localCaptureId,
                sanitizedJpeg = processed.jpegBytes,
                halfFrameSlot = item.halfFrameSlot,
                revealDelaySeconds = item.revealDelaySeconds,
                renderMeta = item.renderMeta,
            )
            val remaining = loadStagedCaptures().filterNot {
                it.sessionId == item.sessionId && it.localCaptureId == item.localCaptureId
            }
            saveStagedCaptures(remaining)
        }
    }

    suspend fun recordLocalTogetherCapture(
        sessionId: String,
        pairingId: String,
        assignmentIndex: Int?,
        captureFormat: String,
        localCaptureId: String,
        jpegBytes: ByteArray,
        revealDelaySeconds: Int?,
        renderMeta: String? = null,
    ) {
        val slot = if (captureFormat == "halfFrame") {
            if (assignmentIndex == 0) "left" else "right"
        } else {
            null
        }
        val processed = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Default) {
            app.luminous.core.together.SharedPhotoUploadProcessor.process(jpegBytes, captureFormat)
        }
        kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            TogetherArtworkComposer.saveMySharedUpload(appContext, sessionId, processed.jpegBytes)
        }
        syncQueue.enqueue(
            sessionId = sessionId,
            pairingId = pairingId,
            uploaderUserId = _uiState.value.currentUserId,
            assignmentIndex = assignmentIndex,
            localCaptureId = localCaptureId,
            sanitizedJpeg = processed.jpegBytes,
            halfFrameSlot = slot,
            revealDelaySeconds = revealDelaySeconds,
            renderMeta = renderMeta,
        )
        val uid = _uiState.value.currentUserId
        if (!uid.isNullOrBlank()) {
            enqueuePendingOp(
                TogetherPendingOp(
                    operationId = localCaptureId.ifBlank { UUID.randomUUID().toString().lowercase() },
                    operationType = TogetherPendingOpType.SHOOT,
                    pairingId = pairingId,
                    sessionId = sessionId,
                    userId = uid,
                    dayKey = _uiState.value.togetherSession?.sessionDate ?: LocalDate.now().toString(),
                    expectedRevision = _uiState.value.togetherSession?.revision,
                    captureFormat = captureFormat,
                    captureFailed = false,
                    createdAtEpochMillis = System.currentTimeMillis(),
                ),
            )
        }
        saveShutterSyncRecord(
            TogetherShutterSyncRecord(
                dayKey = _uiState.value.togetherSession?.sessionDate ?: LocalDate.now().toString(),
                sessionId = sessionId,
                phase = TogetherShutterSyncPhase.CONSUMED,
                needsSync = true,
                updatedAtEpochMillis = System.currentTimeMillis(),
            ),
        )
        runCatching { identityManager.validAccessToken() }
        retryPendingResetIfNeeded()
        retryPendingShootIfNeeded()
        val ts = _uiState.value.togetherSession
        if (ts != null && ts.sessionId == sessionId) {
            syncTogetherSessionPhotos(ts)
        }
    }

    private suspend fun retryPendingResetIfNeeded() {
        val st = _uiState.value
        val activePairing = st.pairingStatus?.pairingId ?: return
        val myId = st.currentUserId
        val ops = loadPendingOps().filter {
            it.operationType == TogetherPendingOpType.RESET_SHUTTER &&
                it.pairingId == activePairing &&
                (myId == null || it.userId == myId)
        }
        if (ops.isEmpty()) return
        val remaining = loadPendingOps().toMutableList()
        for (op in ops) {
            try {
                val updated = sessionService.resetTogetherShutter(
                    sessionId = op.sessionId,
                    operationId = op.operationId,
                    expectedRevision = op.expectedRevision,
                )
                remaining.removeAll { it.operationId == op.operationId }
                savePendingOps(remaining)
                if (_uiState.value.shutterSyncRecord?.phase == TogetherShutterSyncPhase.WITHDRAWN &&
                    _uiState.value.shutterSyncRecord?.dayKey == updated.sessionDate
                ) {
                    saveShutterSyncRecord(
                        TogetherShutterSyncRecord(
                            dayKey = updated.sessionDate,
                            sessionId = updated.sessionId,
                            phase = TogetherShutterSyncPhase.UNCONSUMED,
                            needsSync = false,
                            updatedAtEpochMillis = System.currentTimeMillis(),
                        ),
                    )
                }
                applyTogetherSessionIfNewer(updated)
            } catch (ex: ApiException.HttpStatus) {
                if (ex.statusCode == 404 || ex.statusCode == 409 || ex.statusCode == 410) {
                    remaining.removeAll { it.operationId == op.operationId }
                    savePendingOps(remaining)
                    if (_uiState.value.shutterSyncRecord?.phase == TogetherShutterSyncPhase.WITHDRAWN) {
                        saveShutterSyncRecord(null)
                    }
                }
            } catch (_: Exception) {
                // Keep explicit RESET_SHUTTER operation for next async retry without blocking UI.
            }
        }
    }

    private suspend fun retryPendingShootIfNeeded() {
        processStagedCapturesIfNeeded()
        val st = _uiState.value
        val activePairing = st.pairingStatus?.pairingId ?: return
        val myId = st.currentUserId
        val ops = loadPendingOps().filter {
            it.operationType == TogetherPendingOpType.SHOOT &&
                it.pairingId == activePairing &&
                (myId == null || it.userId == myId)
        }
        if (ops.isEmpty()) return
        val remaining = loadPendingOps().toMutableList()
        for (op in ops) {
            try {
                val updated = sessionService.shootTogether(
                    sessionId = op.sessionId,
                    captureFormat = op.captureFormat,
                    operationId = op.operationId,
                    captureFailed = op.captureFailed,
                )
                remaining.removeAll { it.operationId == op.operationId }
                savePendingOps(remaining)
                if (_uiState.value.shutterSyncRecord?.phase == TogetherShutterSyncPhase.CONSUMED &&
                    _uiState.value.shutterSyncRecord?.dayKey == updated.sessionDate
                ) {
                    saveShutterSyncRecord(
                        TogetherShutterSyncRecord(
                            dayKey = updated.sessionDate,
                            sessionId = updated.sessionId,
                            phase = TogetherShutterSyncPhase.CONSUMED,
                            needsSync = false,
                            updatedAtEpochMillis = System.currentTimeMillis(),
                        ),
                    )
                }
                applyTogetherSessionIfNewer(updated)
            } catch (ex: ApiException.HttpStatus) {
                if (ex.statusCode == 404 || ex.statusCode == 409 || ex.statusCode == 410) {
                    remaining.removeAll { it.operationId == op.operationId }
                    savePendingOps(remaining)
                    if (_uiState.value.shutterSyncRecord?.phase == TogetherShutterSyncPhase.CONSUMED) {
                        saveShutterSyncRecord(null)
                    }
                }
            } catch (_: Exception) {
                // Keep explicit SHOOT operation for next async retry without blocking UI.
            }
        }
    }

    suspend fun syncTogetherSessionPhotos(ts: TogetherSessionPayload) {
        runCatching { identityManager.validAccessToken() }
        retryPendingResetIfNeeded()
        retryPendingShootIfNeeded()
        val activePairing = _uiState.value.pairingStatus?.pairingId
        val fallbackKey = sessionSymmetricKey(ts.sessionId, ts.pairingId)
        val tasks = syncQueue.processPending(
            photoSync = photoSyncService,
            encryptionKey = fallbackKey,
            activePairingId = activePairing,
            keyForTask = { task ->
                sessionSymmetricKey(task.sessionId, task.pairingId ?: ts.pairingId)
            },
        )
        val photos = runCatching { photoSyncService.listSessionPhotos(ts.sessionId) }
            .getOrDefault(_uiState.value.sessionPhotos)
        val myId = _uiState.value.currentUserId
        var partnerBytes = _uiState.value.partnerPhotoBytes
        var partnerBitmap = _uiState.value.partnerDisplayBitmap
        val partnerPhoto = if (myId != null) photos.firstOrNull { it.uploaderUserId != myId && it.downloadAllowed } else null
        if (myId != null) {
            if (partnerPhoto != null) {
                val expectedKey = PartnerRenderCacheKey.make(ts.sessionId, partnerPhoto)
                val needsDownload = downloadedPartnerPhotoId != partnerPhoto.photoId ||
                    downloadedPartnerContentSha256 != partnerPhoto.contentSha256.orEmpty() ||
                    partnerBytes == null
                if (needsDownload) {
                    val secretKey = javax.crypto.spec.SecretKeySpec(fallbackKey, "AES")
                    val downloaded = runCatching { photoSyncService.downloadAndDecryptPhoto(partnerPhoto, secretKey) }
                        .onFailure { android.util.Log.w("TogetherCoordinator", "downloadAndDecryptPhoto failed for ${partnerPhoto.photoId}", it) }
                        .getOrNull()
                    if (downloaded != null) {
                        partnerBytes = downloaded
                        downloadedPartnerPhotoId = partnerPhoto.photoId
                        downloadedPartnerContentSha256 = partnerPhoto.contentSha256.orEmpty()
                        partnerBitmap = null
                        partnerRenderCacheKey = null
                    }
                }
                if (partnerBytes != null && (partnerBitmap == null || partnerRenderCacheKey != expectedKey)) {
                    val rawBytesForRender = partnerBytes
                    partnerBitmap = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Default) {
                        val filmPresets = runCatching {
                            app.luminous.core.storage.SharedAssetLoader(appContext).loadSnapshot().filmPresets
                        }.getOrDefault(emptyList())
                        TogetherArtworkComposer.renderStyledBitmap(
                            rawBytes = rawBytesForRender,
                            metaJson = partnerPhoto.renderMeta,
                            filmPresets = filmPresets,
                        )
                    }
                    partnerRenderCacheKey = expectedKey
                }
            } else {
                partnerBytes = null
                partnerBitmap = null
                downloadedPartnerPhotoId = null
                downloadedPartnerContentSha256 = null
                partnerRenderCacheKey = null
                val existingManifest = TogetherArtworkComposer.manifestForSessionId(
                    ts.sessionId,
                    TogetherArtworkComposer.defaultRootDir(appContext),
                )
                if (existingManifest != null) {
                    val wasComposedFormat = TogetherCaptureMode.parse(existingManifest.captureFormat)?.isComposedFormat == true
                    val dao = attachedArtworkDao
                    val storage = attachedPhotoStorage
                    val myRaw = TogetherArtworkComposer.loadMyOriginalFrameBytes(existingManifest, ts, myId)
                    if (wasComposedFormat && dao != null && storage != null && myRaw != null) {
                        runCatching {
                            val restored = storage.save(myRaw)
                            dao.updatePhotoFiles(
                                dayKey = ts.sessionDate,
                                originalName = restored.originalName,
                                thumbnailName = restored.thumbnailName,
                            )
                        }
                    }
                    TogetherArtworkComposer.clearManifest(appContext, ts.sessionId, ts.sessionDate)
                }
            }
        }
        val serverMyPhoto = if (myId != null) photos.firstOrNull { it.uploaderUserId == myId } else null
        val serverMyMeta = serverMyPhoto?.renderMeta
        val myPhotoMeta = if (TogetherPhotoRenderMeta.decode(serverMyMeta) != null) {
            serverMyMeta
        } else {
            attachedArtworkDao?.getByDayKey(ts.sessionDate)?.let { art ->
                val moment = art.momentJson?.let { mj ->
                    runCatching { json.decodeFromString<app.luminous.models.MomentMetadata>(mj) }.getOrNull()
                }
                TogetherPhotoRenderMeta(
                    filmPresetId = art.filmPresetId,
                    renderSeed = art.renderSeed,
                    seasonalParams = moment?.developmentSnapshot?.resolvedRenderParameters,
                ).encodeCompactJson()
            } ?: serverMyMeta
        }
        val manifest = if (partnerBytes != null && myId != null && attachedArtworkDao != null && attachedPhotoStorage != null) {
            runCatching {
                TogetherArtworkComposer.composeIfReady(
                    context = appContext,
                    session = ts,
                    myUserId = myId,
                    partnerBytes = partnerBytes,
                    artworkDao = attachedArtworkDao!!,
                    photoStorage = attachedPhotoStorage!!,
                    myRenderMeta = myPhotoMeta,
                    partnerRenderMeta = partnerPhoto?.renderMeta,
                    myPhotoId = serverMyPhoto?.photoId,
                    partnerPhotoId = partnerPhoto?.photoId,
                )
            }.getOrNull()
        } else {
            TogetherArtworkComposer.manifestForDayKey(appContext, ts.sessionDate)
        }
        _uiState.update {
            it.copy(
                syncTasks = tasks,
                sessionPhotos = photos,
                partnerPhotoBytes = partnerBytes,
                partnerDisplayBitmap = partnerBitmap,
                composedManifest = manifest,
            )
        }
        val mode = modeFromWire(ts.confirmedCaptureFormat ?: ts.captureFormat)
        val isReady = manifest != null || (mode == TogetherCaptureMode.SAME_PROMPT && ts.revealStatus?.ready == true && partnerBytes != null)
        if (isReady) {
            eventTracker.evaluateArtworkReady(
                sessionId = ts.sessionId,
                dayKey = ts.sessionDate,
                mode = mode,
                isInitialHydration = !hasHydratedSessionState,
            )?.let { enqueuePartnerEvents(listOf(it)) }
        }
    }

    fun isRevealAllowed(session: SharedSessionPayload, photos: List<SharedPhotoPayload>, now: Instant = Instant.now()): Boolean {
        if (session.userAShotAt == null || session.userBShotAt == null) return false
        if (photos.isEmpty()) return false
        return photos.all { photo ->
            if (!photo.downloadAllowed) return@all false
            val revealAt = runCatching { Instant.parse(photo.revealAt) }.getOrNull() ?: return@all false
            !revealAt.isAfter(now)
        }
    }

    fun sessionUiState(): TogetherSessionUiState {
        val state = _uiState.value
        val session = state.currentSession ?: return TogetherSessionUiState.IDLE
        if (session.status == "expired") return TogetherSessionUiState.CANCELLED
        val isInitiator = session.initiatorUserId == state.currentUserId
        val myShot = if (isInitiator) session.userAShotAt else session.userBShotAt
        val partnerShot = if (isInitiator) session.userBShotAt else session.userAShotAt
        val hasFailed = state.syncTasks.any {
            it.sessionId == session.sessionId &&
                (it.state == PhotoSyncTaskState.FAILED || it.state == PhotoSyncTaskState.RETRY_SCHEDULED)
        }
        val hasPending = state.syncTasks.any {
            it.sessionId == session.sessionId &&
                it.state != PhotoSyncTaskState.COMPLETED && it.state != PhotoSyncTaskState.CANCELLED
        }
        return when {
            hasFailed -> TogetherSessionUiState.SYNC_FAILED
            hasPending -> TogetherSessionUiState.UPLOADING
            myShot != null && partnerShot == null -> TogetherSessionUiState.WAITING_FOR_PARTNER
            myShot != null && partnerShot != null ->
                if (isRevealAllowed(session, state.sessionPhotos)) TogetherSessionUiState.READY_TO_REVEAL else TogetherSessionUiState.DEVELOPING
            session.status == "waiting_partner" -> TogetherSessionUiState.AWAITING_PARTNER
            else -> TogetherSessionUiState.ACTIVE
        }
    }

    private fun applyPairingStatus(payload: PairingStatusPayload, userId: String?) {
        val prevState = _uiState.value.relationshipState
        val prevPairingId = _uiState.value.pairingStatus?.pairingId
        prefs.edit().putString("cached_pairing_json", json.encodeToString(payload)).apply()
        val relState = when (payload.status) {
            "active" -> BetweenUsRelationshipState.PAIRED
            "pending" -> BetweenUsRelationshipState.INVITATION_PENDING
            "none", "dissolved" -> BetweenUsRelationshipState.UNPAIRED
            else -> BetweenUsRelationshipState.UNPAIRED
        }
        eventTracker.evaluatePairingTransition(
            previousState = prevState,
            nextState = relState,
            pairingId = payload.pairingId ?: prevPairingId,
            isInitialHydration = !hasHydratedPairingState,
        )?.let { enqueuePartnerEvents(listOf(it)) }
        hasHydratedPairingState = true
        val isPairedNow = relState == BetweenUsRelationshipState.PAIRED
        if (!isPairedNow) {
            hasHydratedSessionState = false
            downloadedPartnerPhotoId = null
            prefs.edit()
                .remove("pending_shoot_session_id")
                .remove("partner_profile_json")
                .remove("cached_together_session_json")
                .apply()
        } else if (payload.partnerProfile != null) {
            prefs.edit().putString("partner_profile_json", json.encodeToString(payload.partnerProfile)).apply()
        }
        val nextUserProfile = if (!isPairedNow && _uiState.value.userProfile.shareBirthday) {
            val updatedSelf = _uiState.value.userProfile.copy(shareBirthday = false)
            prefs.edit().putString("user_profile_json", json.encodeToString(updatedSelf)).apply()
            updatedSelf
        } else {
            _uiState.value.userProfile
        }
        _uiState.update {
            it.copy(
                relationshipState = relState,
                isTogetherScope = isPairedNow,
                pairingStatus = payload,
                userProfile = nextUserProfile,
                partnerProfile = if (isPairedNow) payload.partnerProfile else null,
                currentUserId = userId ?: it.currentUserId,
                togetherSession = if (isPairedNow) it.togetherSession else null,
                currentSession = if (isPairedNow) it.currentSession else null,
                composedManifest = if (isPairedNow) it.composedManifest else null,
                sharedArtworks = if (isPairedNow) it.sharedArtworks else emptyList(),
                partnerPhotoBytes = if (isPairedNow) it.partnerPhotoBytes else null,
                partnerDisplayBitmap = if (isPairedNow) it.partnerDisplayBitmap else null,
                sessionPhotos = if (isPairedNow) it.sessionPhotos else emptyList(),
                syncTasks = if (isPairedNow) it.syncTasks else emptyList(),
                statusBanner = if (isPairedNow) it.statusBanner else null,
            )
        }
    }

    private fun sessionSymmetricKey(sessionId: String, pairingId: String): ByteArray =
        MessageDigest.getInstance("SHA-256")
            .digest("between_us_session_key_$pairingId:$sessionId".toByteArray(Charsets.UTF_8))
}
