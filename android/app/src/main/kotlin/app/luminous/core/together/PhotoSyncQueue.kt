package app.luminous.core.together

import android.graphics.Bitmap
import app.luminous.core.photosync.PhotoSyncService
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.ByteArrayOutputStream
import java.io.File
import java.security.MessageDigest
import java.util.UUID
import javax.crypto.spec.SecretKeySpec
import kotlin.math.max
import kotlin.random.Random

object PhotoPrivacyFilter {
    /**
     * Re-encodes a Bitmap into a clean JPEG without GPS, EXIF camera/device tags, or file paths.
     */
    fun sanitizedSharedJpeg(bitmap: Bitmap, quality: Int = 88): ByteArray {
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, quality, out)
        return out.toByteArray()
    }
}

class PhotoSyncQueue(
    baseDir: File,
    private val json: Json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
    },
) {
    private val queueFile = File(baseDir, "together_sync_queue.json")
    private val uploadsDir = File(baseDir, "together_pending_uploads").apply { mkdirs() }
    private val mutex = Mutex()
    private val tasks = mutableListOf<PhotoSyncTask>()
    private val backoffSeconds = longArrayOf(5L, 15L, 30L, 60L, 300L, 900L)

    init {
        if (queueFile.isFile) {
            runCatching {
                val loaded = json.decodeFromString<List<PhotoSyncTask>>(queueFile.readText())
                tasks.addAll(
                    loaded.map { task ->
                        if (task.state == PhotoSyncTaskState.UPLOADING) {
                            task.copy(state = PhotoSyncTaskState.PENDING)
                        } else {
                            task
                        }
                    },
                )
            }
        }
    }

    suspend fun allTasks(): List<PhotoSyncTask> = mutex.withLock { tasks.toList() }

    suspend fun enqueue(
        sessionId: String,
        localCaptureId: String,
        sanitizedJpeg: ByteArray,
        halfFrameSlot: String?,
        revealDelaySeconds: Int?,
        pairingId: String? = null,
        uploaderUserId: String? = null,
        assignmentIndex: Int? = null,
        renderMeta: String? = null,
    ): PhotoSyncTask = mutex.withLock {
        val taskId = UUID.randomUUID().toString().lowercase()
        val file = File(uploadsDir, "$taskId.jpg")
        file.writeBytes(sanitizedJpeg)
        val shaHex = MessageDigest.getInstance("SHA-256")
            .digest(sanitizedJpeg)
            .joinToString("") { "%02x".format(it) }
        val now = System.currentTimeMillis()
        val task = PhotoSyncTask(
            taskId = taskId,
            sessionId = sessionId,
            pairingId = pairingId,
            uploaderUserId = uploaderUserId,
            assignmentIndex = assignmentIndex,
            localCaptureId = localCaptureId,
            localFilePath = file.absolutePath,
            state = PhotoSyncTaskState.PENDING,
            retryCount = 0,
            createdAtMillis = now,
            updatedAtMillis = now,
            contentSha256 = shaHex,
            idempotencyKey = "idem-$localCaptureId-${shaHex.take(12)}",
            halfFrameSlot = halfFrameSlot,
            revealDelaySeconds = revealDelaySeconds,
            renderMeta = renderMeta,
        )
        tasks.add(task)
        persistLocked()
        task
    }

    suspend fun processPending(
        photoSync: PhotoSyncService,
        encryptionKey: ByteArray,
        activePairingId: String? = null,
        keyForTask: ((PhotoSyncTask) -> ByteArray)? = null,
    ): List<PhotoSyncTask> =
        mutex.withLock {
            val now = System.currentTimeMillis()
            for (i in tasks.indices) {
                val task = tasks[i]
                if (task.state != PhotoSyncTaskState.PENDING && task.state != PhotoSyncTaskState.RETRY_SCHEDULED) {
                    continue
                }
                if (activePairingId != null && task.pairingId != null && task.pairingId != activePairingId) {
                    tasks[i] = tasks[i].copy(
                        state = PhotoSyncTaskState.CANCELLED,
                        lastError = "pairing_mismatch",
                        updatedAtMillis = now,
                    )
                    persistLocked()
                    continue
                }
                val nextRetry = task.nextRetryAtMillis
                if (nextRetry != null && nextRetry > now) continue

                tasks[i] = task.copy(state = PhotoSyncTaskState.UPLOADING, updatedAtMillis = now)
                persistLocked()

                val file = File(task.localFilePath)
                if (!file.isFile) {
                    tasks[i] = tasks[i].copy(
                        state = PhotoSyncTaskState.FAILED,
                        lastError = "local_file_missing",
                        updatedAtMillis = System.currentTimeMillis(),
                    )
                    persistLocked()
                    continue
                }

                try {
                    val existing = runCatching { photoSync.listSessionPhotos(task.sessionId) }.getOrNull()
                    val matched = existing?.firstOrNull { it.contentSha256 == task.contentSha256 }
                    if (matched != null) {
                        tasks[i] = tasks[i].copy(
                            remotePhotoId = matched.photoId,
                            state = PhotoSyncTaskState.COMPLETED,
                            lastError = null,
                            updatedAtMillis = System.currentTimeMillis(),
                        )
                        persistLocked()
                        continue
                    }

                    val resolvedKey = keyForTask?.invoke(task) ?: encryptionKey
                    val uploaded = photoSync.uploadEncryptedPhoto(
                        sessionId = task.sessionId,
                        plaintext = file.readBytes(),
                        encryptionKey = SecretKeySpec(resolvedKey, "AES"),
                        idempotencyKey = task.idempotencyKey,
                        halfFrameSlot = task.halfFrameSlot,
                        revealDelaySeconds = task.revealDelaySeconds,
                        renderMeta = task.renderMeta,
                    )
                    tasks[i] = tasks[i].copy(
                        remotePhotoId = uploaded.photoId,
                        state = PhotoSyncTaskState.COMPLETED,
                        lastError = null,
                        updatedAtMillis = System.currentTimeMillis(),
                    )
                    persistLocked()
                } catch (ex: app.luminous.core.network.ApiException.HttpStatus) {
                    if (ex.statusCode == 404 || ex.statusCode == 409 || ex.statusCode == 410) {
                        tasks[i] = tasks[i].copy(
                            state = PhotoSyncTaskState.CANCELLED,
                            lastError = ex.message,
                            updatedAtMillis = System.currentTimeMillis(),
                        )
                        persistLocked()
                        continue
                    }
                    val nextCount = tasks[i].retryCount + 1
                    val baseDelay = backoffSeconds[minOf(nextCount - 1, backoffSeconds.lastIndex)]
                    val jitter = baseDelay * Random.nextDouble(-0.15, 0.15)
                    val delayMillis = max(1000L, ((baseDelay + jitter) * 1000).toLong())
                    tasks[i] = tasks[i].copy(
                        retryCount = nextCount,
                        state = PhotoSyncTaskState.RETRY_SCHEDULED,
                        nextRetryAtMillis = System.currentTimeMillis() + delayMillis,
                        lastError = ex.message,
                        updatedAtMillis = System.currentTimeMillis(),
                    )
                    persistLocked()
                } catch (ex: Exception) {
                    val nextCount = tasks[i].retryCount + 1
                    val baseDelay = backoffSeconds[minOf(nextCount - 1, backoffSeconds.lastIndex)]
                    val jitter = baseDelay * Random.nextDouble(-0.15, 0.15)
                    val delayMillis = max(1000L, ((baseDelay + jitter) * 1000).toLong())
                    tasks[i] = tasks[i].copy(
                        retryCount = nextCount,
                        state = PhotoSyncTaskState.RETRY_SCHEDULED,
                        nextRetryAtMillis = System.currentTimeMillis() + delayMillis,
                        lastError = ex.message,
                        updatedAtMillis = System.currentTimeMillis(),
                    )
                    persistLocked()
                }
            }
            tasks.toList()
        }

    suspend fun cancelActiveTasks() = mutex.withLock {
        val now = System.currentTimeMillis()
        for (i in tasks.indices) {
            val s = tasks[i].state
            if (s != PhotoSyncTaskState.COMPLETED && s != PhotoSyncTaskState.CANCELLED) {
                tasks[i] = tasks[i].copy(state = PhotoSyncTaskState.CANCELLED, updatedAtMillis = now)
            }
        }
        persistLocked()
    }

    suspend fun removeTasks(sessionId: String) = mutex.withLock {
        tasks.filter { it.sessionId == sessionId }.forEach { task ->
            runCatching { File(task.localFilePath).delete() }
        }
        tasks.removeAll { it.sessionId == sessionId }
        persistLocked()
    }

    private fun persistLocked() {
        runCatching {
            queueFile.parentFile?.mkdirs()
            queueFile.writeText(json.encodeToString(tasks))
        }
    }
}
