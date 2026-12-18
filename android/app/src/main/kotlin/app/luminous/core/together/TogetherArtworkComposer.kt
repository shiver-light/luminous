package app.luminous.core.together

import android.content.Context
import android.graphics.Bitmap
import app.luminous.core.acrosstime.DoubleExposureRenderer
import app.luminous.core.acrosstime.HalfFrameRenderer
import app.luminous.core.imaging.FilmEngine
import app.luminous.core.imaging.FilmRenderQuality
import app.luminous.core.imaging.ImageAdjustments
import app.luminous.core.imaging.ImageOrientationHelper
import app.luminous.core.seasonal.ResolvedSeasonalRenderParameters
import app.luminous.core.session.TogetherSessionPayload
import app.luminous.core.storage.PhotoStorageService
import app.luminous.core.storage.SharedAssetLoader
import app.luminous.core.storage.db.ArtworkDao
import app.luminous.models.FilmProfile
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.decodeFromJsonElement
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.io.ByteArrayOutputStream
import java.io.File

@Serializable
data class TogetherRenderAdjustments(
    val film: Boolean = false,
    val exposure: Float = 0f,
    val contrast: Float = 1f,
    val saturation: Float = 1f,
    val warmth: Float = 0f,
    val sharpness: Float = 0f,
    val highlights: Float = 1f,
    val shadows: Float = 0f,
    val paperMode: String? = null,
    val autoPaperEnabled: Boolean = false,
    val autoPaperTemplateId: String? = null,
) {
    fun toImageAdjustments(): ImageAdjustments = ImageAdjustments(
        exposure = exposure,
        contrast = contrast,
        saturation = saturation,
        warmth = warmth,
        sharpness = sharpness,
        highlights = highlights,
        shadows = shadows,
        paperMode = paperMode,
        autoPaperEnabled = autoPaperEnabled,
        autoPaperTemplateId = autoPaperTemplateId,
    )
}

@Serializable
data class TogetherPhotoRenderMeta(
    val filmPresetId: String? = null,
    val filmProfileVersion: Int? = null,
    val renderSeed: Long? = null,
    val seasonalParams: ResolvedSeasonalRenderParameters? = null,
    val adjustments: TogetherRenderAdjustments? = null,
    val paperMode: String? = null,
    val autoPaperEnabled: Boolean? = null,
    val autoPaperTemplateId: String? = null,
) {
    fun encodeCompactJson(): String? =
        runCatching { TogetherArtworkComposer.json.encodeToString(this) }.getOrNull()

    companion object {
        private const val B64_PREFIX = "b64:"

        fun encodeAsciiSafe(rawJson: String): String {
            if (rawJson.startsWith(B64_PREFIX)) return rawJson
            val b64 = java.util.Base64.getEncoder().encodeToString(rawJson.toByteArray(Charsets.UTF_8))
            return "$B64_PREFIX$b64"
        }

        fun decode(raw: String?): TogetherPhotoRenderMeta? {
            if (raw.isNullOrBlank()) return null
            val jsonText = if (raw.startsWith(B64_PREFIX)) {
                runCatching {
                    String(java.util.Base64.getDecoder().decode(raw.removePrefix(B64_PREFIX)), Charsets.UTF_8)
                }.onFailure {
                    android.util.Log.w("TogetherRenderMeta", "Failed to base64 decode renderMeta: ${it.javaClass.simpleName}")
                }.getOrNull() ?: return null
            } else {
                raw
            }
            val obj = runCatching {
                TogetherArtworkComposer.json.parseToJsonElement(jsonText).jsonObject
            }.onFailure {
                android.util.Log.w("TogetherRenderMeta", "Failed to parse renderMeta JSON: ${it.javaClass.simpleName}")
            }.getOrNull() ?: return null
            return decodeResilient(obj)
        }

        private fun decodeResilient(obj: JsonObject): TogetherPhotoRenderMeta {
            val rawFilmId = runCatching { obj["filmPresetId"]?.jsonPrimitive?.contentOrNull }.getOrNull()
            val filmPresetId = canonicalFilmId(rawFilmId)
            val filmProfileVersion = runCatching { obj["filmProfileVersion"]?.jsonPrimitive?.intOrNull }.getOrNull()
            val renderSeed = runCatching {
                val content = obj["renderSeed"]?.jsonPrimitive?.contentOrNull?.trim()
                if (content.isNullOrEmpty()) null
                else content.toLongOrNull() ?: content.toULongOrNull()?.toLong() ?: java.math.BigInteger(content).toLong()
            }.getOrNull()
            val seasonalParams = runCatching {
                obj["seasonalParams"]?.let { el ->
                    if (el.toString() == "null") null
                    else TogetherArtworkComposer.json.decodeFromJsonElement<ResolvedSeasonalRenderParameters>(el)
                }
            }.getOrNull()
            val adjustments = runCatching {
                obj["adjustments"]?.let { el ->
                    if (el.toString() == "null") null
                    else TogetherArtworkComposer.json.decodeFromJsonElement<TogetherRenderAdjustments>(el)
                }
            }.getOrNull()
            val paperMode = runCatching { obj["paperMode"]?.jsonPrimitive?.contentOrNull }.getOrNull()
            val autoPaperEnabled = runCatching { obj["autoPaperEnabled"]?.jsonPrimitive?.booleanOrNull }.getOrNull()
            val autoPaperTemplateId = runCatching { obj["autoPaperTemplateId"]?.jsonPrimitive?.contentOrNull }.getOrNull()
            return TogetherPhotoRenderMeta(
                filmPresetId = filmPresetId,
                filmProfileVersion = filmProfileVersion,
                renderSeed = renderSeed,
                seasonalParams = seasonalParams,
                adjustments = adjustments,
                paperMode = paperMode,
                autoPaperEnabled = autoPaperEnabled,
                autoPaperTemplateId = autoPaperTemplateId,
            )
        }

        fun canonicalFilmId(raw: String?): String? {
            val trimmed = raw?.trim()?.takeIf { it.isNotEmpty() } ?: return null
            return when (trimmed) {
                "polaroidSX70" -> "polaroid_sx70"
                "polaroid600", "classic600", "classic-600" -> "polaroid_600"
                "polaroidSpectra" -> "polaroid_spectra"
                "polaroidType669" -> "polaroid_type669"
                else -> trimmed
            }
        }
    }
}

@Serializable
data class TogetherComposedManifest(
    val sessionId: String,
    val dayKey: String,
    val captureFormat: String,
    val composedOriginalName: String = "",
    val composedThumbnailName: String = "",
    val role01OriginalPath: String,
    val role02OriginalPath: String,
    val role01UserId: String,
    val role02UserId: String,
    val composedAtEpochMillis: Long,
    val role01RenderMeta: String? = null,
    val role02RenderMeta: String? = null,
    val partnerPhotoId: String? = null,
    val composerVersion: Int? = null,
    val pairingId: String? = null,
    val sessionRevision: Long? = null,
    val sharedSeed: Long? = null,
    val role01PhotoId: String? = null,
    val role02PhotoId: String? = null,
    val role01ShotAt: String? = null,
    val role02ShotAt: String? = null,
    val compositionRenderMeta: String? = null,
) {
    companion object {
        const val CURRENT_COMPOSER_VERSION = 2
    }
}

typealias TogetherArtworkManifest = TogetherComposedManifest

object TogetherArtworkComposer {
    internal val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    fun defaultRootDir(context: Context): File =
        File(context.filesDir, "luminous_photos/together_composed")

    /**
     * Bakes EXIF orientation into upright pixel data so raw frames and cross-platform compositions
     * never depend on EXIF orientation tags.
     */
    fun normalizeUprightJpeg(bytes: ByteArray, quality: Int = 92): ByteArray {
        val bmp = ImageOrientationHelper.decodeOrientedBitmap(bytes) ?: return bytes
        return try {
            val out = ByteArrayOutputStream()
            bmp.compress(Bitmap.CompressFormat.JPEG, quality, out)
            val normalized = out.toByteArray()
            if (normalized.isNotEmpty()) normalized else bytes
        } finally {
            bmp.recycle()
        }
    }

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

    private fun normalizeFilmPresetId(raw: String?): String? =
        TogetherPhotoRenderMeta.canonicalFilmId(raw)

    suspend fun renderStyledBitmap(
        rawBytes: ByteArray,
        metaJson: String?,
        filmPresets: List<FilmProfile>,
    ): Bitmap? {
        val meta = TogetherPhotoRenderMeta.decode(metaJson)
        val normalizedFilmId = normalizeFilmPresetId(meta?.filmPresetId)
        val profile = if (!normalizedFilmId.isNullOrBlank() && normalizedFilmId != SharedAssetLoader.ORIGINAL_FILM_ID) {
            filmPresets.firstOrNull { it.id == normalizedFilmId }
        } else {
            null
        }
        val baseAdjustments = meta?.adjustments?.toImageAdjustments()
            ?: presetAdjustmentsFallback(normalizedFilmId)
            ?: ImageAdjustments()
        val extraAdjustments = if (profile == null && meta?.autoPaperEnabled == true) {
            baseAdjustments.copy(
                paperMode = meta.paperMode ?: app.luminous.core.imaging.PaperMode.AUTO.wireValue,
                autoPaperEnabled = true,
                autoPaperTemplateId = meta.autoPaperTemplateId,
            )
        } else {
            baseAdjustments
        }
        if (profile != null) {
            val rendered = FilmEngine.renderBitmap(
                imageBytes = rawBytes,
                profile = profile,
                seed = meta?.renderSeed ?: 1L,
                adjustments = extraAdjustments,
                quality = FilmRenderQuality.Preview(maxDimension = 1600, includePaper = true),
                seasonalParams = meta?.seasonalParams,
            )
            if (rendered != null) return rendered
        } else if (!extraAdjustments.isIdentity) {
            val rendered = FilmEngine.renderBitmap(
                imageBytes = rawBytes,
                profile = SharedAssetLoader.createOriginalFilmProfile(),
                seed = meta?.renderSeed ?: 1L,
                adjustments = extraAdjustments,
                quality = FilmRenderQuality.Preview(maxDimension = 1600, includePaper = true),
                seasonalParams = meta?.seasonalParams,
            )
            if (rendered != null) return rendered
        }
        return withContext(Dispatchers.Default) {
            ImageOrientationHelper.decodeOrientedBitmap(rawBytes)
        }
    }

    private fun presetAdjustmentsFallback(filmPresetId: String?): ImageAdjustments? = when (filmPresetId) {
        "warmFilm" -> ImageAdjustments(exposure = 0.05f, contrast = 1.05f, saturation = 1.08f, warmth = 0.35f, highlights = 0.92f, shadows = 0.06f)
        "coolFilm" -> ImageAdjustments(exposure = 0.0f, contrast = 1.06f, saturation = 0.92f, warmth = -0.35f, highlights = 0.95f, shadows = 0.04f)
        "monochrome" -> ImageAdjustments(exposure = 0.0f, contrast = 1.18f, saturation = 0.0f, warmth = 0.0f, sharpness = 0.15f, highlights = 0.95f, shadows = 0.05f)
        "muted" -> ImageAdjustments(exposure = 0.04f, contrast = 0.94f, saturation = 0.72f, warmth = 0.05f, highlights = 0.9f, shadows = 0.1f)
        "vintage" -> ImageAdjustments(exposure = -0.05f, contrast = 0.96f, saturation = 0.85f, warmth = 0.25f, highlights = 0.85f, shadows = 0.12f)
        "highContrast" -> ImageAdjustments(exposure = 0.0f, contrast = 1.28f, saturation = 1.05f, warmth = 0.0f, sharpness = 0.2f, highlights = 1.0f, shadows = -0.1f)
        else -> null
    }

    private fun resolveFilmAndAdjustments(
        meta: TogetherPhotoRenderMeta?,
        filmPresets: List<FilmProfile>,
    ): Pair<FilmProfile?, ImageAdjustments> {
        if (meta == null) return null to ImageAdjustments()
        val normalizedFilmId = normalizeFilmPresetId(meta.filmPresetId)
        val profile = if (!normalizedFilmId.isNullOrBlank() && normalizedFilmId != SharedAssetLoader.ORIGINAL_FILM_ID) {
            filmPresets.firstOrNull { it.id == normalizedFilmId }
        } else {
            null
        }
        val baseAdj = meta.adjustments?.toImageAdjustments()
            ?: presetAdjustmentsFallback(normalizedFilmId)
            ?: ImageAdjustments()
        val adj = if (profile == null && meta.autoPaperEnabled == true) {
            baseAdj.copy(
                paperMode = meta.paperMode ?: app.luminous.core.imaging.PaperMode.AUTO.wireValue,
                autoPaperEnabled = true,
                autoPaperTemplateId = meta.autoPaperTemplateId,
            )
        } else {
            baseAdj
        }
        return profile to adj
    }

    suspend fun composeIfReady(
        context: Context,
        session: TogetherSessionPayload,
        myUserId: String,
        partnerBytes: ByteArray,
        artworkDao: ArtworkDao,
        photoStorage: PhotoStorageService,
        myRenderMeta: String? = null,
        partnerRenderMeta: String? = null,
        myPhotoId: String? = null,
        partnerPhotoId: String? = null,
        compositionRenderMeta: String? = null,
        rootDir: File = defaultRootDir(context),
    ): TogetherComposedManifest? {
        val mode = TogetherCaptureMode.resolve(session.confirmedCaptureFormat, session.captureFormat) ?: return null
        val format = mode.wireCaptureFormat
        val isComposedFormat = mode.isComposedFormat
        val dayKey = session.sessionDate

        val sorted = session.assignments.sortedBy { it.assignmentIndex }
        val resolvedRole01Id = sorted.getOrNull(0)?.userId ?: session.userAId
        val resolvedRole02Id = sorted.getOrNull(1)?.userId ?: session.userBId
        val role01IsMine = (resolvedRole01Id == myUserId)
        val incoming01 = if (role01IsMine) myRenderMeta else partnerRenderMeta
        val incoming02 = if (role01IsMine) partnerRenderMeta else myRenderMeta
        val incoming01PhotoId = if (role01IsMine) myPhotoId else partnerPhotoId
        val incoming02PhotoId = if (role01IsMine) partnerPhotoId else myPhotoId
        val role01ShotAt = if (resolvedRole01Id == session.userAId) session.userAShotAt else session.userBShotAt
        val role02ShotAt = if (resolvedRole02Id == session.userAId) session.userAShotAt else session.userBShotAt

        manifestForSessionId(session.sessionId, rootDir)?.let { existing ->
            val artwork = artworkDao.getByDayKey(dayKey)
            val roleFilesExist = File(existing.role01OriginalPath).exists() &&
                File(existing.role02OriginalPath).exists()
            val composedMatches = if (isComposedFormat) {
                artwork != null &&
                    existing.composedOriginalName.isNotBlank() &&
                    artwork.originalName == existing.composedOriginalName
            } else {
                true
            }
            val partnerPhotoChanged = existing.partnerPhotoId != null &&
                partnerPhotoId != null &&
                existing.partnerPhotoId != partnerPhotoId
            val rolePhotoIdsMatch = (existing.role01PhotoId == null || incoming01PhotoId == null || existing.role01PhotoId == incoming01PhotoId) &&
                (existing.role02PhotoId == null || incoming02PhotoId == null || existing.role02PhotoId == incoming02PhotoId)
            val formatMatches = TogetherCaptureMode.parse(existing.captureFormat) == mode
            val versionMatches = (existing.composerVersion ?: 1) >= TogetherComposedManifest.CURRENT_COMPOSER_VERSION || !isComposedFormat
            val compositionMatches = (existing.compositionRenderMeta == compositionRenderMeta) ||
                (existing.compositionRenderMeta == null && compositionRenderMeta == null)
            val renderMetasMatch = (existing.role01RenderMeta == incoming01 || incoming01 == null) &&
                (existing.role02RenderMeta == incoming02 || incoming02 == null)

            if (roleFilesExist && composedMatches && !partnerPhotoChanged && rolePhotoIdsMatch &&
                formatMatches && versionMatches && compositionMatches && renderMetasMatch
            ) {
                val nextPartnerPhotoId = existing.partnerPhotoId ?: partnerPhotoId
                val next01PhotoId = existing.role01PhotoId ?: incoming01PhotoId
                val next02PhotoId = existing.role02PhotoId ?: incoming02PhotoId
                val next01ShotAt = existing.role01ShotAt ?: role01ShotAt
                val next02ShotAt = existing.role02ShotAt ?: role02ShotAt
                if (nextPartnerPhotoId != existing.partnerPhotoId ||
                    next01PhotoId != existing.role01PhotoId ||
                    next02PhotoId != existing.role02PhotoId ||
                    next01ShotAt != existing.role01ShotAt ||
                    next02ShotAt != existing.role02ShotAt ||
                    existing.sessionRevision != session.revision
                ) {
                    val updated = existing.copy(
                        partnerPhotoId = nextPartnerPhotoId,
                        role01PhotoId = next01PhotoId,
                        role02PhotoId = next02PhotoId,
                        role01ShotAt = next01ShotAt,
                        role02ShotAt = next02ShotAt,
                        pairingId = session.pairingId,
                        sessionRevision = session.revision,
                        sharedSeed = session.sharedSeed,
                        composerVersion = TogetherComposedManifest.CURRENT_COMPOSER_VERSION,
                    )
                    withContext(Dispatchers.IO) {
                        val sessionDir = File(rootDir, session.sessionId).apply { mkdirs() }
                        File(sessionDir, "manifest.json").writeText(json.encodeToString(updated))
                    }
                    return updated
                }
                return existing
            }
        }

        val artwork = artworkDao.getByDayKey(dayKey) ?: return null
        val myBytes = loadMySharedUpload(context, session.sessionId, rootDir) ?: run {
            val rawLocal = runCatching { photoStorage.readOriginal(artwork.originalName) }.getOrNull() ?: return null
            val processed = SharedPhotoUploadProcessor.process(rawLocal, format).jpegBytes
            saveMySharedUpload(context, session.sessionId, processed, rootDir)
            processed
        }
        val ordered = resolveOrderedFrames(session, myUserId, myBytes, partnerBytes) ?: return null
        val (role01Id, rawRole01Bytes) = ordered.first
        val (role02Id, rawRole02Bytes) = ordered.second
        val role01Meta = if (role01Id == myUserId) myRenderMeta else partnerRenderMeta
        val role02Meta = if (role02Id == myUserId) myRenderMeta else partnerRenderMeta

        val meta01 = TogetherPhotoRenderMeta.decode(role01Meta)
        val meta02 = TogetherPhotoRenderMeta.decode(role02Meta)
        val effectiveCompositionMeta = TogetherPhotoRenderMeta.decode(compositionRenderMeta) ?: meta01 ?: meta02
        val resolvedCompositionMetaJson = compositionRenderMeta ?: effectiveCompositionMeta?.encodeCompactJson()
        val filmPresets = if (isComposedFormat) {
            runCatching { SharedAssetLoader(context).loadSnapshot().filmPresets }.getOrDefault(emptyList())
        } else {
            emptyList()
        }
        val (profile01, adj01) = resolveFilmAndAdjustments(meta01, filmPresets)
        val (profile02, adj02) = resolveFilmAndAdjustments(meta02, filmPresets)
        val (compositionProfile, compositionAdj) = resolveFilmAndAdjustments(effectiveCompositionMeta, filmPresets)

        val (upright01, upright02, composedBytes) = withContext(Dispatchers.Default) {
            val u1 = normalizeUprightJpeg(rawRole01Bytes)
            val u2 = normalizeUprightJpeg(rawRole02Bytes)
            val rendered = when (format) {
                "halfFrame" -> HalfFrameRenderer.renderJpeg(
                    firstBytes = u1,
                    secondBytes = u2,
                    profile = profile01,
                    secondProfile = profile02,
                    firstSeed = meta01?.renderSeed ?: session.sharedSeed,
                    secondSeed = meta02?.renderSeed ?: (session.sharedSeed xor 0x9E3779B9L),
                    firstAdjustments = adj01,
                    secondAdjustments = adj02,
                    firstSeasonalParams = meta01?.seasonalParams,
                    secondSeasonalParams = meta02?.seasonalParams,
                    firstDateLabel = dayKey,
                    secondDateLabel = dayKey,
                    isFullResolution = true,
                )
                "doubleExposure" -> DoubleExposureRenderer.renderJpeg(
                    firstBytes = u1,
                    secondBytes = u2,
                    profile = compositionProfile,
                    seed = effectiveCompositionMeta?.renderSeed ?: session.sharedSeed,
                    adjustments = compositionAdj,
                    seasonalParams = effectiveCompositionMeta?.seasonalParams,
                    isFullResolution = true,
                )
                else -> null
            }
            if (isComposedFormat && rendered == null) return@withContext null
            Triple(u1, u2, rendered)
        } ?: return null

        val saved = composedBytes?.let { photoStorage.save(it) }
        val manifest = withContext(Dispatchers.IO) {
            val sessionDir = File(rootDir, session.sessionId).apply { mkdirs() }
            val role01File = File(sessionDir, "role01.jpg")
            val role02File = File(sessionDir, "role02.jpg")
            role01File.writeBytes(upright01)
            role02File.writeBytes(upright02)

            val m = TogetherComposedManifest(
                sessionId = session.sessionId,
                dayKey = dayKey,
                captureFormat = format,
                composedOriginalName = saved?.originalName ?: "",
                composedThumbnailName = saved?.thumbnailName ?: "",
                role01OriginalPath = role01File.absolutePath,
                role02OriginalPath = role02File.absolutePath,
                role01UserId = role01Id,
                role02UserId = role02Id,
                composedAtEpochMillis = System.currentTimeMillis(),
                role01RenderMeta = role01Meta,
                role02RenderMeta = role02Meta,
                partnerPhotoId = partnerPhotoId,
                composerVersion = TogetherComposedManifest.CURRENT_COMPOSER_VERSION,
                pairingId = session.pairingId,
                sessionRevision = session.revision,
                sharedSeed = session.sharedSeed,
                role01PhotoId = incoming01PhotoId,
                role02PhotoId = incoming02PhotoId,
                role01ShotAt = role01ShotAt,
                role02ShotAt = role02ShotAt,
                compositionRenderMeta = resolvedCompositionMetaJson,
            )
            File(sessionDir, "manifest.json").writeText(json.encodeToString(m))
            val byDayDir = File(rootDir, "by_day").apply { mkdirs() }
            File(byDayDir, "$dayKey.txt").writeText(session.sessionId)
            m
        }

        if (isComposedFormat && saved != null) {
            artworkDao.updatePhotoFiles(
                dayKey = dayKey,
                originalName = saved.originalName,
                thumbnailName = saved.thumbnailName,
            )
        }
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

    fun clearManifest(
        context: Context,
        sessionId: String,
        dayKey: String,
        rootDir: File = defaultRootDir(context),
    ) {
        runCatching { File(rootDir, sessionId).deleteRecursively() }
        val indexFile = File(File(rootDir, "by_day"), "$dayKey.txt")
        if (indexFile.exists() && indexFile.readText().trim() == sessionId) {
            runCatching { indexFile.delete() }
        }
    }

    fun loadMyOriginalFrameBytes(
        manifest: TogetherComposedManifest,
        session: TogetherSessionPayload,
        myUserId: String,
    ): ByteArray? {
        val sorted = session.assignments.sortedBy { it.assignmentIndex }
        val role01Id = if (sorted.size >= 2) sorted[0].userId else session.userAId
        val path = if (role01Id == myUserId) manifest.role01OriginalPath else manifest.role02OriginalPath
        return loadOriginalFrameBytes(path)
    }

    fun saveMySharedUpload(
        context: Context,
        sessionId: String,
        bytes: ByteArray,
        rootDir: File = defaultRootDir(context),
    ) {
        if (sessionId.isBlank() || bytes.isEmpty()) return
        runCatching {
            val sessionDir = File(rootDir, sessionId)
            sessionDir.mkdirs()
            val target = File(sessionDir, "my_shared_upload.jpg")
            val tmp = File(sessionDir, "my_shared_upload.jpg.tmp")
            tmp.writeBytes(bytes)
            if (!tmp.renameTo(target)) {
                target.writeBytes(bytes)
                tmp.delete()
            }
        }
    }

    fun loadMySharedUpload(
        context: Context,
        sessionId: String,
        rootDir: File = defaultRootDir(context),
    ): ByteArray? {
        if (sessionId.isBlank()) return null
        return runCatching {
            val f = File(File(rootDir, sessionId), "my_shared_upload.jpg")
            f.takeIf { it.exists() }?.readBytes()
        }.getOrNull()
    }
}

data class SharedPhotoUploadPolicy(
    val captureFormat: String,
    val maxLongEdge: Int,
    val initialQuality: Int,
    val targetBytes: Int,
    val minQuality: Int,
    val hardMaxBytes: Int = 8_000_000,
) {
    companion object {
        fun forFormat(captureFormat: String): SharedPhotoUploadPolicy =
            when (TogetherCaptureMode.parse(captureFormat)) {
                TogetherCaptureMode.TWO_HALVES -> SharedPhotoUploadPolicy(
                    captureFormat = "halfFrame",
                    maxLongEdge = 2560,
                    initialQuality = 90,
                    targetBytes = 1_500_000,
                    minQuality = 82,
                )
                TogetherCaptureMode.DOUBLE_EXPOSURE -> SharedPhotoUploadPolicy(
                    captureFormat = "doubleExposure",
                    maxLongEdge = 2880,
                    initialQuality = 92,
                    targetBytes = 2_500_000,
                    minQuality = 85,
                )
                TogetherCaptureMode.SAME_PROMPT, null -> SharedPhotoUploadPolicy(
                    captureFormat = "single",
                    maxLongEdge = 2880,
                    initialQuality = 90,
                    targetBytes = 2_000_000,
                    minQuality = 82,
                )
            }
    }
}

data class SharedPhotoUploadResult(
    val jpegBytes: ByteArray,
    val originalWidth: Int,
    val originalHeight: Int,
    val originalBytes: Int,
    val uploadWidth: Int,
    val uploadHeight: Int,
    val uploadBytes: Int,
    val jpegQuality: Int,
    val encodeDurationMs: Long,
    val compressionRatio: Double,
    val captureFormat: String,
)

object SharedPhotoUploadProcessor {
    fun process(rawBytes: ByteArray, captureFormat: String): SharedPhotoUploadResult {
        val startMs = System.currentTimeMillis()
        val policy = SharedPhotoUploadPolicy.forFormat(captureFormat)
        val originalBytes = rawBytes.size

        val uprightBmp = ImageOrientationHelper.decodeOrientedBitmap(rawBytes)
            ?: return SharedPhotoUploadResult(
                jpegBytes = rawBytes,
                originalWidth = 0,
                originalHeight = 0,
                originalBytes = originalBytes,
                uploadWidth = 0,
                uploadHeight = 0,
                uploadBytes = originalBytes,
                jpegQuality = policy.initialQuality,
                encodeDurationMs = 0L,
                compressionRatio = 1.0,
                captureFormat = policy.captureFormat,
            )

        val origW = uprightBmp.width
        val origH = uprightBmp.height
        val maxEdge = maxOf(origW, origH)
        var currentScale = if (maxEdge > policy.maxLongEdge) {
            policy.maxLongEdge.toFloat() / maxEdge.toFloat()
        } else {
            1.0f
        }

        var bestBytes = rawBytes
        var bestQuality = policy.initialQuality
        var finalW = origW
        var finalH = origH

        try {
            for (dimPass in 0 until 3) {
                val targetW = maxOf(1, kotlin.math.round(origW * currentScale).toInt())
                val targetH = maxOf(1, kotlin.math.round(origH * currentScale).toInt())
                val scaledBmp = if (targetW != origW || targetH != origH) {
                    Bitmap.createScaledBitmap(uprightBmp, targetW, targetH, true)
                } else {
                    uprightBmp
                }
                finalW = scaledBmp.width
                finalH = scaledBmp.height
                try {
                    fun encodeAt(q: Int): ByteArray {
                        val out = ByteArrayOutputStream()
                        scaledBmp.compress(Bitmap.CompressFormat.JPEG, q, out)
                        return out.toByteArray()
                    }

                    var q = policy.initialQuality
                    var encoded = encodeAt(q)
                    bestBytes = encoded
                    bestQuality = q

                    if (encoded.size > policy.targetBytes && q > policy.minQuality) {
                        val midQ = (q + policy.minQuality) / 2
                        if (midQ < q && midQ > policy.minQuality) {
                            encoded = encodeAt(midQ)
                            bestBytes = encoded
                            bestQuality = midQ
                        }
                        if (encoded.size > policy.targetBytes) {
                            encoded = encodeAt(policy.minQuality)
                            bestBytes = encoded
                            bestQuality = policy.minQuality
                        }
                    }
                } finally {
                    if (scaledBmp !== uprightBmp) {
                        scaledBmp.recycle()
                    }
                }

                if (bestBytes.size <= policy.hardMaxBytes || dimPass == 2) {
                    break
                }
                currentScale *= 0.85f
            }
        } finally {
            uprightBmp.recycle()
        }

        val elapsedMs = (System.currentTimeMillis() - startMs).coerceAtLeast(0L)
        val ratio = if (originalBytes > 0) bestBytes.size.toDouble() / originalBytes.toDouble() else 1.0
        android.util.Log.d(
            "SharedPhotoUpload",
            "format=${policy.captureFormat} orig=${origW}x${origH}(${originalBytes}B) upload=${finalW}x${finalH}(${bestBytes.size}B) q=$bestQuality ratio=${"%.2f".format(ratio)} ms=$elapsedMs",
        )
        return SharedPhotoUploadResult(
            jpegBytes = bestBytes,
            originalWidth = origW,
            originalHeight = origH,
            originalBytes = originalBytes,
            uploadWidth = finalW,
            uploadHeight = finalH,
            uploadBytes = bestBytes.size,
            jpegQuality = bestQuality,
            encodeDurationMs = elapsedMs,
            compressionRatio = ratio,
            captureFormat = policy.captureFormat,
        )
    }
}
