package app.luminous.core.together

import android.graphics.Bitmap
import app.luminous.core.photosync.PhotoSyncService
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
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
    private var isProcessing = false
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
    ): PhotoSyncTask {
        val taskId = UUID.randomUUID().toString().lowercase()
        val file = File(uploadsDir, "$taskId.jpg")
        val shaHex = withContext(Dispatchers.IO) {
            file.writeBytes(sanitizedJpeg)
            MessageDigest.getInstance("SHA-256")
                .digest(sanitizedJpeg)
                .joinToString("") { "%02x".format(it) }
        }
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
        return mutex.withLock {
            tasks.add(task)
            persistLocked()
            task
        }
    }

    suspend fun processPending(
        photoSync: PhotoSyncService,
        encryptionKey: ByteArray,
        activePairingId: String? = null,
        keyForTask: ((PhotoSyncTask) -> ByteArray)? = null,
    ): List<PhotoSyncTask> {
        val candidates = mutex.withLock {
            if (isProcessing) return tasks.toList()
            isProcessing = true
            val now = System.currentTimeMillis()
            val selected = mutableListOf<PhotoSyncTask>()
            for (i in tasks.indices) {
                if (tasks[i].state == PhotoSyncTaskState.UPLOADING && now - tasks[i].updatedAtMillis > 45_000L) {
                    tasks[i] = tasks[i].copy(state = PhotoSyncTaskState.PENDING)
                }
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

                val uploading = task.copy(state = PhotoSyncTaskState.UPLOADING, updatedAtMillis = now)
                tasks[i] = uploading
                selected.add(uploading)
            }
            if (selected.isNotEmpty()) {
                persistLocked()
            }
            selected
        }

        try {
            for (task in candidates) {
                val stillPresent = mutex.withLock { tasks.any { it.taskId == task.taskId } }
                if (!stillPresent) continue

                val file = File(task.localFilePath)
                if (!file.isFile) {
                    updateTaskLocked(task.taskId) {
                        it.copy(
                            state = PhotoSyncTaskState.FAILED,
                            lastError = "local_file_missing",
                            updatedAtMillis = System.currentTimeMillis(),
                        )
                    }
                    continue
                }

                try {
                    val existing = runCatching { photoSync.listSessionPhotos(task.sessionId) }.getOrNull()
                    val matched = existing?.firstOrNull { it.contentSha256 == task.contentSha256 }
                    if (matched != null) {
                        updateTaskLocked(task.taskId) {
                            it.copy(
                                remotePhotoId = matched.photoId,
                                state = PhotoSyncTaskState.COMPLETED,
                                lastError = null,
                                updatedAtMillis = System.currentTimeMillis(),
                            )
                        }
                        continue
                    }

                    val resolvedKey = keyForTask?.invoke(task) ?: encryptionKey
                    val plaintext = withContext(Dispatchers.IO) { file.readBytes() }
                    val uploaded = photoSync.uploadEncryptedPhoto(
                        sessionId = task.sessionId,
                        plaintext = plaintext,
                        encryptionKey = SecretKeySpec(resolvedKey, "AES"),
                        idempotencyKey = task.idempotencyKey,
                        halfFrameSlot = task.halfFrameSlot,
                        revealDelaySeconds = task.revealDelaySeconds,
                        renderMeta = task.renderMeta,
                    )
                    updateTaskLocked(task.taskId) {
                        it.copy(
                            remotePhotoId = uploaded.photoId,
                            state = PhotoSyncTaskState.COMPLETED,
                            lastError = null,
                            updatedAtMillis = System.currentTimeMillis(),
                        )
                    }
                } catch (ex: app.luminous.core.network.ApiException.HttpStatus) {
                    if (ex.statusCode == 404 || ex.statusCode == 409 || ex.statusCode == 410) {
                        updateTaskLocked(task.taskId) {
                            it.copy(
                                state = PhotoSyncTaskState.CANCELLED,
                                lastError = ex.message,
                                updatedAtMillis = System.currentTimeMillis(),
                            )
                        }
                        continue
                    }
                    updateTaskLocked(task.taskId) { current ->
                        val nextCount = current.retryCount + 1
                        val baseDelay = backoffSeconds[minOf(nextCount - 1, backoffSeconds.lastIndex)]
                        val jitter = baseDelay * Random.nextDouble(-0.15, 0.15)
                        val delayMillis = max(1000L, ((baseDelay + jitter) * 1000).toLong())
                        current.copy(
                            retryCount = nextCount,
                            state = PhotoSyncTaskState.RETRY_SCHEDULED,
                            nextRetryAtMillis = System.currentTimeMillis() + delayMillis,
                            lastError = ex.message,
                            updatedAtMillis = System.currentTimeMillis(),
                        )
                    }
                } catch (ex: Exception) {
                    updateTaskLocked(task.taskId) { current ->
                        val nextCount = current.retryCount + 1
                        val baseDelay = backoffSeconds[minOf(nextCount - 1, backoffSeconds.lastIndex)]
                        val jitter = baseDelay * Random.nextDouble(-0.15, 0.15)
                        val delayMillis = max(1000L, ((baseDelay + jitter) * 1000).toLong())
                        current.copy(
                            retryCount = nextCount,
                            state = PhotoSyncTaskState.RETRY_SCHEDULED,
                            nextRetryAtMillis = System.currentTimeMillis() + delayMillis,
                            lastError = ex.message,
                            updatedAtMillis = System.currentTimeMillis(),
                        )
                    }
                }
            }
        } finally {
            mutex.withLock {
                isProcessing = false
            }
        }
        return mutex.withLock { tasks.toList() }
    }

    private suspend fun updateTaskLocked(taskId: String, transform: (PhotoSyncTask) -> PhotoSyncTask) {
        mutex.withLock {
            val idx = tasks.indexOfFirst { it.taskId == taskId }
            if (idx >= 0) {
                tasks[idx] = transform(tasks[idx])
                persistLocked()
            }
        }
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
