package app.luminous.core.together

import android.content.Context
import app.luminous.core.acrosstime.DoubleExposureRenderer
import app.luminous.core.acrosstime.HalfFrameRenderer
import app.luminous.core.session.TogetherSessionPayload
import app.luminous.core.storage.PhotoStorageService
import app.luminous.core.storage.db.ArtworkDao
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.File

@Serializable
data class TogetherComposedManifest(
    val sessionId: String,
    val dayKey: String,
    val captureFormat: String,
    val composedOriginalName: String,
    val composedThumbnailName: String,
    val role01OriginalPath: String,
    val role02OriginalPath: String,
    val role01UserId: String,
    val role02UserId: String,
    val composedAtEpochMillis: Long,
)

object TogetherArtworkComposer {
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    fun defaultRootDir(context: Context): File =
        File(context.filesDir, "luminous_photos/together_composed")

    fun resolveOrderedFrames(
        session: TogetherSessionPayload,
        myUserId: String,
        myBytes: ByteArray,
        partnerBytes: ByteArray,
    ): Pair<Pair<String, ByteArray>, Pair<String, ByteArray>>? {
        val sorted = session.assignments.sortedBy { it.assignmentIndex }
        val role01Id: String
        val role02Id: String
        if (sorted.size >= 2) {
            role01Id = sorted[0].userId
            role02Id = sorted[1].userId
        } else {
            role01Id = session.userAId
            role02Id = session.userBId
        }
        val bytesFor: (String) -> ByteArray? = { userId ->
            when {
                userId == myUserId -> myBytes
                userId == session.userAId || userId == session.userBId -> partnerBytes
                else -> null
            }
        }
        val firstBytes = bytesFor(role01Id) ?: return null
        val secondBytes = bytesFor(role02Id) ?: return null
        return (role01Id to firstBytes) to (role02Id to secondBytes)
    }

    suspend fun composeIfReady(
        context: Context,
        session: TogetherSessionPayload,
        myUserId: String,
        partnerBytes: ByteArray,
        artworkDao: ArtworkDao,
        photoStorage: PhotoStorageService,
        rootDir: File = defaultRootDir(context),
    ): TogetherComposedManifest? {
        val format = session.confirmedCaptureFormat ?: session.captureFormat
        if (format != "halfFrame" && format != "doubleExposure") return null
        val dayKey = session.sessionDate

        manifestForSessionId(session.sessionId, rootDir)?.let { existing ->
            val artwork = artworkDao.getByDayKey(dayKey)
            if (artwork != null && artwork.originalName == existing.composedOriginalName) {
                return existing
            }
        }

        val artwork = artworkDao.getByDayKey(dayKey) ?: return null
        val myBytes = runCatching { photoStorage.readOriginal(artwork.originalName) }.getOrNull() ?: return null
        val ordered = resolveOrderedFrames(session, myUserId, myBytes, partnerBytes) ?: return null
        val (role01Id, role01Bytes) = ordered.first
        val (role02Id, role02Bytes) = ordered.second

        val composedBytes = withContext(Dispatchers.Default) {
            when (format) {
                "halfFrame" -> HalfFrameRenderer.renderJpeg(
                    firstBytes = role01Bytes,
                    secondBytes = role02Bytes,
                    profile = null,
                    firstSeed = session.sharedSeed,
                    secondSeed = session.sharedSeed xor 0x9E3779B9L,
                    firstDateLabel = dayKey,
                    secondDateLabel = dayKey,
                    isFullResolution = true,
                )
                "doubleExposure" -> DoubleExposureRenderer.renderJpeg(
                    firstBytes = role01Bytes,
                    secondBytes = role02Bytes,
                    profile = null,
                    seed = session.sharedSeed,
                    isFullResolution = true,
                )
                else -> null
            }
        } ?: return null

        val saved = photoStorage.save(composedBytes)
        val manifest = withContext(Dispatchers.IO) {
            val sessionDir = File(rootDir, session.sessionId).apply { mkdirs() }
            val role01File = File(sessionDir, "role01.jpg")
            val role02File = File(sessionDir, "role02.jpg")
            role01File.writeBytes(role01Bytes)
            role02File.writeBytes(role02Bytes)

            val m = TogetherComposedManifest(
                sessionId = session.sessionId,
                dayKey = dayKey,
                captureFormat = format,
                composedOriginalName = saved.originalName,
                composedThumbnailName = saved.thumbnailName,
                role01OriginalPath = role01File.absolutePath,
                role02OriginalPath = role02File.absolutePath,
                role01UserId = role01Id,
                role02UserId = role02Id,
                composedAtEpochMillis = System.currentTimeMillis(),
            )
            File(sessionDir, "manifest.json").writeText(json.encodeToString(m))
            val byDayDir = File(rootDir, "by_day").apply { mkdirs() }
            File(byDayDir, "$dayKey.txt").writeText(session.sessionId)
            m
        }

        artworkDao.updatePhotoFiles(
            dayKey = dayKey,
            originalName = saved.originalName,
            thumbnailName = saved.thumbnailName,
        )
        return manifest
    }

    fun manifestForSessionId(sessionId: String, rootDir: File): TogetherComposedManifest? {
        val file = File(File(rootDir, sessionId), "manifest.json")
        if (!file.exists()) return null
        return runCatching { json.decodeFromString<TogetherComposedManifest>(file.readText()) }.getOrNull()
    }

    fun manifestForDayKey(
        context: Context,
        dayKey: String,
        rootDir: File = defaultRootDir(context),
    ): TogetherComposedManifest? {
        val indexFile = File(File(rootDir, "by_day"), "$dayKey.txt")
        if (!indexFile.exists()) return null
        val sessionId = indexFile.readText().trim()
        if (sessionId.isEmpty()) return null
        return manifestForSessionId(sessionId, rootDir)
    }

    fun loadOriginalFrameBytes(path: String): ByteArray? =
        runCatching { File(path).takeIf { it.exists() }?.readBytes() }.getOrNull()
}
