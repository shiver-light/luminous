package app.luminous.core.chroma

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import app.luminous.core.acrosstime.AcrossTimeCoordinator
import app.luminous.core.acrosstime.AcrossTimeWorkState
import app.luminous.core.acrosstime.CaptureFormat
import app.luminous.core.acrosstime.DoubleExposureRenderer
import app.luminous.core.imaging.FilmEngine
import app.luminous.core.imaging.FilmRenderQuality
import app.luminous.core.imaging.ImageAdjustments
import app.luminous.core.storage.PhotoStorageService
import app.luminous.core.storage.SharedCatalogSnapshot
import app.luminous.core.storage.db.ArtworkDao
import app.luminous.models.FilmProfile
import app.luminous.models.MomentMetadata
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.util.Collections
import kotlin.math.roundToInt

class ChromaCoordinator(
    private val artworkDao: ArtworkDao,
    private val photoStorage: PhotoStorageService,
    private val acrossTimeCoordinator: AcrossTimeCoordinator,
    val palette: ChromaPalette,
    val config: ChromaAnalysisConfig,
    private val catalogProvider: () -> SharedCatalogSnapshot?,
    private val todayKeyProvider: () -> String,
) {
    private val json = Json { ignoreUnknownKeys = true }
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val analysisMutex = Mutex()
    private val inFlightDayKeys = Collections.synchronizedSet(mutableSetOf<String>())
    private val cancelledDayKeys = Collections.synchronizedSet(mutableSetOf<String>())
    private var backfillJob: Job? = null

    fun decode(chromaJson: String?): ChromaSignature? {
        if (chromaJson.isNullOrBlank()) return null
        return runCatching { json.decodeFromString<ChromaSignature>(chromaJson) }.getOrNull()
    }

    fun encode(signature: ChromaSignature): String = json.encodeToString(signature)

    fun invalidate(dayKey: String) {
        cancelledDayKeys.add(dayKey)
        inFlightDayKeys.remove(dayKey)
    }

    suspend fun analyzeArtworkIfNeeded(dayKey: String): ChromaSignature? = analysisMutex.withLock {
        val artwork = artworkDao.getByDayKey(dayKey) ?: return@withLock null
        if (artwork.deletedAtEpochMillis != null) return@withLock null

        val existing = decode(artwork.chromaJson)
        if (existing != null &&
            existing.analysisStatus == ChromaAnalysisStatus.COMPLETED &&
            existing.algorithmVersion == config.algorithmVersion
        ) {
            return@withLock existing
        }

        if (!inFlightDayKeys.add(dayKey)) return@withLock null
        cancelledDayKeys.remove(dayKey)

        try {
            val capturedOriginalName = artwork.originalName
            val adjustments = artwork.adjustmentsJson?.let {
                runCatching { json.decodeFromString<ImageAdjustments>(it) }.getOrNull()
            } ?: ImageAdjustments()
            val momentMeta = artwork.momentJson?.let {
                runCatching { json.decodeFromString<MomentMetadata>(it) }.getOrNull()
            }
            val catalog = catalogProvider()
            val profile = catalog?.filmPresets?.firstOrNull { it.id == artwork.filmPresetId }

            val linkedWork = artwork.workId?.let { acrossTimeCoordinator.workForId(it) }
                ?: acrossTimeCoordinator.workForDayKey(dayKey)

            var resultSignature: ChromaSignature? = null

            if (linkedWork != null) {
                var work = linkedWork
                val workProfile = work.filmProfileID?.let { pid ->
                    catalog?.filmPresets?.firstOrNull { it.id == pid }
                } ?: profile

                if (work.format == CaptureFormat.HALF_FRAME) {
                    val first = work.firstCapture
                    val second = work.secondCapture
                    if (work.state == AcrossTimeWorkState.COMPLETED && first != null && second != null) {
                        val bmp1 = renderEffectiveBitmap(
                            imageName = first.sourceImageName,
                            profile = workProfile,
                            seed = first.filmSeed ?: 1L,
                            adjustments = ImageAdjustments(),
                            seasonalParams = first.developmentSnapshot?.resolvedRenderParameters,
                        )
                        val bmp2 = renderEffectiveBitmap(
                            imageName = second.sourceImageName,
                            profile = workProfile,
                            seed = second.filmSeed ?: 2L,
                            adjustments = ImageAdjustments(),
                            seasonalParams = second.developmentSnapshot?.resolvedRenderParameters,
                        )
                        val sig1 = bmp1?.let { ChromaAnalyzer.analyze(it, palette, config, first.sourceImageName)?.signature }
                        val sig2 = bmp2?.let { ChromaAnalyzer.analyze(it, palette, config, second.sourceImageName)?.signature }
                        val finalSig = if (bmp1 != null && bmp2 != null) {
                            ChromaAnalyzer.analyzePair(bmp1, bmp2, palette, config, work.finalImageName)?.signature
                        } else {
                            sig2 ?: sig1
                        }
                        bmp1?.recycle()
                        bmp2?.recycle()

                        if (sig1 != null) work = work.copy(firstCapture = first.copy(chromaSignature = sig1))
                        if (sig2 != null) work = work.copy(secondCapture = second.copy(chromaSignature = sig2))
                        work = work.copy(finalChromaSignature = finalSig)
                        acrossTimeCoordinator.save(work)
                        resultSignature = if (dayKey == work.firstCaptureDate) (sig1 ?: finalSig) else (sig2 ?: finalSig)
                    } else if (first != null && dayKey == work.firstCaptureDate) {
                        val bmp1 = renderEffectiveBitmap(
                            imageName = first.sourceImageName,
                            profile = workProfile,
                            seed = first.filmSeed ?: 1L,
                            adjustments = ImageAdjustments(),
                            seasonalParams = first.developmentSnapshot?.resolvedRenderParameters,
                        )
                        val sig1 = bmp1?.let { ChromaAnalyzer.analyze(it, palette, config, first.sourceImageName)?.signature }
                        bmp1?.recycle()
                        if (sig1 != null) {
                            work = work.copy(firstCapture = first.copy(chromaSignature = sig1))
                            acrossTimeCoordinator.save(work)
                            resultSignature = sig1
                        }
                    }
                } else if (work.format == CaptureFormat.DOUBLE_EXPOSURE) {
                    val first = work.firstCapture
                    val second = work.secondCapture
                    if (work.state == AcrossTimeWorkState.COMPLETED && first != null && second != null) {
                        val bmp1 = renderEffectiveBitmap(
                            imageName = first.sourceImageName,
                            profile = workProfile,
                            seed = first.filmSeed ?: 1L,
                            adjustments = ImageAdjustments(),
                            seasonalParams = first.developmentSnapshot?.resolvedRenderParameters,
                        )
                        val bmp2 = renderEffectiveBitmap(
                            imageName = second.sourceImageName,
                            profile = workProfile,
                            seed = second.filmSeed ?: 2L,
                            adjustments = ImageAdjustments(),
                            seasonalParams = second.developmentSnapshot?.resolvedRenderParameters,
                        )
                        val sig1 = bmp1?.let { ChromaAnalyzer.analyze(it, palette, config, first.sourceImageName)?.signature }
                        val sig2 = bmp2?.let { ChromaAnalyzer.analyze(it, palette, config, second.sourceImageName)?.signature }
                        bmp1?.recycle()
                        bmp2?.recycle()

                        var finalSig: ChromaSignature? = null
                        val firstRaw = runCatching { photoStorage.readOriginal(first.sourceImageName) }.getOrNull()
                        val secondRaw = runCatching { photoStorage.readOriginal(second.sourceImageName) }.getOrNull()
                        if (firstRaw != null && secondRaw != null) {
                            val blendedBmp = DoubleExposureRenderer.renderBitmap(
                                firstBytes = firstRaw,
                                secondBytes = secondRaw,
                                profile = workProfile,
                                seed = work.filmSeed ?: 1L,
                                blendMode = work.blendMode,
                                seasonalParams = work.finalDevelopmentSnapshot?.resolvedRenderParameters,
                                isFullResolution = false,
                            )
                            if (blendedBmp != null) {
                                val cropped = cropPaperIfNeeded(blendedBmp, workProfile)
                                finalSig = ChromaAnalyzer.analyze(cropped, palette, config, work.finalImageName)?.signature
                                if (cropped !== blendedBmp) cropped.recycle()
                                blendedBmp.recycle()
                            }
                        }

                        if (sig1 != null) work = work.copy(firstCapture = first.copy(chromaSignature = sig1))
                        if (sig2 != null) work = work.copy(secondCapture = second.copy(chromaSignature = sig2))
                        work = work.copy(finalChromaSignature = finalSig)
                        acrossTimeCoordinator.save(work)
                        resultSignature = if (dayKey == work.firstCaptureDate) (sig1 ?: finalSig) else (finalSig ?: sig2)
                    } else if (first != null && dayKey == work.firstCaptureDate) {
                        val bmp1 = renderEffectiveBitmap(
                            imageName = first.sourceImageName,
                            profile = workProfile,
                            seed = first.filmSeed ?: 1L,
                            adjustments = ImageAdjustments(),
                            seasonalParams = first.developmentSnapshot?.resolvedRenderParameters,
                        )
                        val sig1 = bmp1?.let { ChromaAnalyzer.analyze(it, palette, config, first.sourceImageName)?.signature }
                        bmp1?.recycle()
                        if (sig1 != null) {
                            work = work.copy(firstCapture = first.copy(chromaSignature = sig1))
                            acrossTimeCoordinator.save(work)
                            resultSignature = sig1
                        }
                    }
                }
            }

            if (resultSignature == null) {
                val bmp = renderEffectiveBitmap(
                    imageName = capturedOriginalName,
                    profile = profile,
                    seed = artwork.renderSeed,
                    adjustments = adjustments,
                    seasonalParams = momentMeta?.developmentSnapshot?.resolvedRenderParameters,
                )
                if (bmp != null) {
                    resultSignature = withContext(Dispatchers.Default) {
                        ChromaAnalyzer.analyze(bmp, palette, config, capturedOriginalName)?.signature
                    }
                    bmp.recycle()
                }
            }

            val finalSig = resultSignature ?: return@withLock null
            if (cancelledDayKeys.contains(dayKey)) return@withLock null

            val latest = artworkDao.getByDayKey(dayKey) ?: return@withLock null
            if (latest.deletedAtEpochMillis != null || latest.originalName != capturedOriginalName) {
                return@withLock null
            }

            artworkDao.updateChromaJson(dayKey, encode(finalSig))
            return@withLock finalSig
        } finally {
            inFlightDayKeys.remove(dayKey)
        }
    }

    fun scheduleBackfill(priorityDayKeys: List<String> = emptyList()) {
        backfillJob?.cancel()
        backfillJob = scope.launch {
            val all = artworkDao.getAllActive()
            val pending = all.filter { art ->
                val sig = decode(art.chromaJson)
                sig == null || sig.analysisStatus != ChromaAnalysisStatus.COMPLETED
            }
            if (pending.isEmpty()) return@launch
            val prioritySet = priorityDayKeys.toSet()
            val today = todayKeyProvider()
            val monthPrefix = today.take(7)
            val yearPrefix = today.take(4)

            val sorted = pending.sortedWith(
                compareBy<app.luminous.core.storage.db.ArtworkEntity> {
                    when {
                        it.dayKey in prioritySet -> 0
                        it.dayKey.startsWith(monthPrefix) -> 1
                        it.dayKey.startsWith(yearPrefix) -> 2
                        else -> 3
                    }
                }.thenByDescending { it.dayKey },
            )

            for (art in sorted) {
                analyzeArtworkIfNeeded(art.dayKey)
                delay(40)
            }
        }
    }

    private suspend fun renderEffectiveBitmap(
        imageName: String,
        profile: FilmProfile?,
        seed: Long,
        adjustments: ImageAdjustments,
        seasonalParams: app.luminous.core.seasonal.ResolvedSeasonalRenderParameters?,
    ): Bitmap? {
        val bytes = runCatching { photoStorage.readOriginal(imageName) }.getOrNull() ?: return null
        if (profile != null) {
            val rendered = FilmEngine.renderBitmap(
                imageBytes = bytes,
                profile = profile,
                seed = seed,
                adjustments = adjustments,
                quality = FilmRenderQuality.Preview(maxDimension = 256, includePaper = false),
                seasonalParams = seasonalParams,
            )
            if (rendered != null) return rendered
        }
        return BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
    }

    private fun cropPaperIfNeeded(bitmap: Bitmap, profile: FilmProfile?): Bitmap {
        val t = profile?.paperTemplate ?: return bitmap
        if (t.outputWidth <= 0 || t.outputHeight <= 0) return bitmap
        val x = (bitmap.width * (t.leftInset.toDouble() / t.outputWidth.toDouble())).roundToInt().coerceIn(0, bitmap.width - 1)
        val y = (bitmap.height * (t.topInset.toDouble() / t.outputHeight.toDouble())).roundToInt().coerceIn(0, bitmap.height - 1)
        val w = (bitmap.width * (t.imageWidth.toDouble() / t.outputWidth.toDouble())).roundToInt().coerceIn(1, bitmap.width - x)
        val h = (bitmap.height * (t.imageHeight.toDouble() / t.outputHeight.toDouble())).roundToInt().coerceIn(1, bitmap.height - y)
        return Bitmap.createBitmap(bitmap, x, y, w, h)
    }
}
