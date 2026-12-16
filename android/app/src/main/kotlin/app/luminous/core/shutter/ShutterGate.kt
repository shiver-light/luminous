package app.luminous.core.shutter

import app.luminous.core.storage.db.ArtworkDao
import app.luminous.core.storage.db.ShutterDao
import app.luminous.core.storage.db.ShutterRecordEntity
import app.luminous.core.time.Clock
import app.luminous.core.time.DayKeyProvider
import app.luminous.core.time.SystemClock
import app.luminous.models.InspirationMode
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.time.Instant
import java.time.ZoneId
import java.util.UUID

data class ShutterSnapshot(
    val dayKey: String,
    val state: ShutterState,
    val captureToken: String,
    val consumedAt: Instant,
    val timeZoneId: String,
    val lastError: String? = null,
)

sealed class ShutterException(override val message: String) : Exception(message) {
    data object AlreadyUsed : ShutterException("今日快门已使用。")
    data object CameraUnavailable : ShutterException("相机尚未就绪，今日快门仍可使用。")
    data object ClaimFailed : ShutterException("快门资格未能保存，尚未拍摄。")
    data object CaptureFailed : ShutterException("快门已按下，但照片未能成功保存。")
    data object PromptNotSelected : ShutterException("请先确认今日自选命题，快门尚未使用。")
}

interface CameraCapturing {
    suspend fun preflight()
    suspend fun capture(): ByteArray
}

interface ShutterStore {
    suspend fun getByDayKey(dayKey: String): ShutterSnapshot?
    suspend fun getAll(): List<ShutterSnapshot>
    suspend fun insertAtomic(snapshot: ShutterSnapshot)
    suspend fun updateState(dayKey: String, state: ShutterState, lastError: String? = null)
}

class RoomShutterStore(private val dao: ShutterDao) : ShutterStore {
    override suspend fun getByDayKey(dayKey: String): ShutterSnapshot? =
        dao.getByDayKey(dayKey)?.toSnapshot()

    override suspend fun getAll(): List<ShutterSnapshot> =
        dao.getAll().map { it.toSnapshot() }

    override suspend fun insertAtomic(snapshot: ShutterSnapshot) {
        dao.insert(
            ShutterRecordEntity(
                dayKey = snapshot.dayKey,
                stateRaw = snapshot.state.rawValue,
                captureToken = snapshot.captureToken,
                consumedAtEpochMillis = snapshot.consumedAt.toEpochMilli(),
                timeZoneId = snapshot.timeZoneId,
                lastError = snapshot.lastError,
            ),
        )
    }

    override suspend fun updateState(dayKey: String, state: ShutterState, lastError: String?) {
        dao.updateState(dayKey = dayKey, stateRaw = state.rawValue, lastError = lastError)
    }

    private fun ShutterRecordEntity.toSnapshot(): ShutterSnapshot =
        ShutterSnapshot(
            dayKey = dayKey,
            state = ShutterState.fromRaw(stateRaw),
            captureToken = captureToken,
            consumedAt = Instant.ofEpochMilli(consumedAtEpochMillis),
            timeZoneId = timeZoneId,
            lastError = lastError,
        )
}

interface DailyPromptValidator {
    suspend fun validateBeforeClaim(dayKey: String): Boolean
}

data class ClaimResult(
    val record: ShutterSnapshot,
    val isNew: Boolean,
)

class ShutterGate(
    private val store: ShutterStore,
    private val clock: Clock = SystemClock,
    private val zoneProvider: () -> ZoneId = { ZoneId.systemDefault() },
    private val dayKeys: DayKeyProvider = DayKeyProvider(zoneProvider),
    private val promptValidator: DailyPromptValidator? = null,
    private val acrossTimeReadyProvider: (suspend (String) -> Boolean)? = null,
    private val captureContextReadyProvider: (suspend (String) -> Boolean?)? = null,
    private val beforeClaimSave: (suspend () -> Unit)? = null,
) {
    private val mutex = Mutex()

    suspend fun record(dayKey: String): ShutterSnapshot? =
        mutex.withLock { store.getByDayKey(dayKey) }

    suspend fun allRecords(): List<ShutterSnapshot> =
        mutex.withLock { store.getAll() }

    suspend fun claim(token: String = UUID.randomUUID().toString()): ClaimResult =
        mutex.withLock {
            val now = clock.now()
            val key = dayKeys.key(now)

            val overrideReady = captureContextReadyProvider?.invoke(key)
            val acrossTimeReady = acrossTimeReadyProvider?.invoke(key) == true
            if (overrideReady != null) {
                if (!overrideReady) throw ShutterException.PromptNotSelected
            } else if (!acrossTimeReady && promptValidator != null) {
                val ready = promptValidator.validateBeforeClaim(key)
                if (!ready) throw ShutterException.PromptNotSelected
            }

            val existing = store.getByDayKey(key)
            if (existing != null) {
                if (existing.captureToken == token) {
                    return@withLock ClaimResult(existing, isNew = false)
                }
                throw ShutterException.AlreadyUsed
            }

            val snapshot = ShutterSnapshot(
                dayKey = key,
                state = ShutterState.CAPTURING,
                captureToken = token,
                consumedAt = now,
                timeZoneId = zoneProvider().id,
                lastError = null,
            )

            try {
                beforeClaimSave?.invoke()
                store.insertAtomic(snapshot)
            } catch (t: Throwable) {
                throw ShutterException.ClaimFailed
            }
            ClaimResult(snapshot, isNew = true)
        }

    suspend fun capture(
        camera: CameraCapturing,
        token: String = UUID.randomUUID().toString(),
    ): Pair<ShutterSnapshot, ByteArray> {
        try {
            camera.preflight()
        } catch (t: Throwable) {
            throw ShutterException.CameraUnavailable
        }

        val claim = claim(token)
        if (!claim.isNew) throw ShutterException.AlreadyUsed

        return try {
            val data = camera.capture()
            if (data.isEmpty()) throw ShutterException.CaptureFailed
            mutex.withLock {
                store.updateState(claim.record.dayKey, ShutterState.PROCESSING, null)
                val updated = store.getByDayKey(claim.record.dayKey) ?: throw ShutterException.ClaimFailed
                updated to data
            }
        } catch (t: Throwable) {
            mutex.withLock {
                runCatching {
                    store.updateState(claim.record.dayKey, ShutterState.FAILED_CONSUMED, "captureOrProcessing")
                }
            }
            throw ShutterException.CaptureFailed
        }
    }

    suspend fun markSaved(dayKey: String, pendingReveal: Boolean) = mutex.withLock {
        store.getByDayKey(dayKey) ?: throw ShutterException.ClaimFailed
        val target = if (pendingReveal) ShutterState.PENDING_REVEAL else ShutterState.REVEALED
        store.updateState(dayKey, target, null)
    }

    suspend fun markDeleted(dayKey: String) = mutex.withLock {
        store.getByDayKey(dayKey) ?: throw ShutterException.ClaimFailed
        store.updateState(dayKey, ShutterState.DELETED, null)
    }

    suspend fun markFailed(dayKey: String, reason: String) = mutex.withLock {
        store.getByDayKey(dayKey) ?: throw ShutterException.ClaimFailed
        store.updateState(dayKey, ShutterState.FAILED_CONSUMED, reason)
    }

    suspend fun recover(artworkDao: ArtworkDao? = null) = mutex.withLock {
        val nowMillis = clock.now().toEpochMilli()
        for (record in store.getAll()) {
            when (record.state) {
                ShutterState.CAPTURING -> {
                    store.updateState(record.dayKey, ShutterState.FAILED_CONSUMED, "interrupted")
                }
                ShutterState.PROCESSING -> {
                    val artwork = artworkDao?.getByDayKey(record.dayKey)
                    if (artwork != null && artwork.deletedAtEpochMillis == null) {
                        val target = if (nowMillis >= artwork.revealAtEpochMillis) {
                            ShutterState.REVEALED
                        } else {
                            ShutterState.PENDING_REVEAL
                        }
                        store.updateState(record.dayKey, target, null)
                    } else {
                        store.updateState(record.dayKey, ShutterState.FAILED_CONSUMED, "interrupted")
                    }
                }
                else -> Unit
            }
        }
    }
}
