package app.luminous.features.momentarchive

import android.graphics.Bitmap
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import app.luminous.app.LuminousAppContainer
import app.luminous.core.acrosstime.AcrossTimeWork
import app.luminous.core.archive.LightPeriodClassifier
import app.luminous.core.chroma.ChromaSignature
import app.luminous.core.archive.LunarPhaseCalculator
import app.luminous.core.imaging.FilmEngine
import app.luminous.core.imaging.FilmRenderQuality
import app.luminous.core.imaging.ImageAdjustments
import app.luminous.core.storage.db.ArtworkEntity
import app.luminous.models.InspirationMode
import app.luminous.models.MomentMetadata
import app.luminous.models.PhotoPrompt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import java.io.File
import java.time.Instant
import java.time.ZoneId

data class TogetherArchiveInfo(
    val dayKey: String,
    val captureFormat: String,
    val composedBitmap: Bitmap?,
    val role01Bitmap: Bitmap?,
    val role02Bitmap: Bitmap?,
    val role01Label: String = "01",
    val role02Label: String = "02",
    val timeDeltaText: String? = null,
) {
    val allBitmaps: List<Bitmap>
        get() = listOfNotNull(composedBitmap, role01Bitmap, role02Bitmap)

    val formatTitle: String
        get() = when (captureFormat) {
            "halfFrame" -> "半格"
            "doubleExposure" -> "双曝"
            else -> "单题"
        }

    val composedHeaderLabel: String
        get() = if (captureFormat == "doubleExposure") "00 / DOUBLE EXPOSURE" else "00 / TOGETHER"

    companion object {
        fun computeTimeDelta(shot01: String?, shot02: String?): String? {
            if (shot01.isNullOrBlank() || shot02.isNullOrBlank()) return null
            val i1 = runCatching { Instant.parse(shot01) }.getOrNull() ?: return null
            val i2 = runCatching { Instant.parse(shot02) }.getOrNull() ?: return null
            val mins = kotlin.math.abs(java.time.Duration.between(i1, i2).toMinutes())
            if (mins < 1) return "< 1m apart"
            val h = mins / 60
            val m = mins % 60
            return if (h > 0) String.format("%02dh %02dm apart", h, m) else String.format("%02dm apart", m)
        }
    }
}

data class MomentArchiveUiState(
    val isLoading: Boolean = true,
    val dayKey: String = "",
    val artwork: ArtworkEntity? = null,
    val promptTitle: String = "今日作品",
    val promptTheme: PhotoPrompt? = null,
    val filmName: String? = null,
    val thumbnailBitmap: Bitmap? = null,
    val moment: MomentMetadata? = null,
    val acrossTimeWork: AcrossTimeWork? = null,
    val togetherArchive: TogetherArchiveInfo? = null,
    val chromaSignature: ChromaSignature? = null,
    val shareFile: File? = null,
    val errorMessage: String? = null,
)

class MomentArchiveViewModel(
    private val container: LuminousAppContainer,
    private val dayKey: String,
) : ViewModel() {
    private val json = Json { ignoreUnknownKeys = true }
    private val _uiState = MutableStateFlow(MomentArchiveUiState(dayKey = dayKey))
    val uiState: StateFlow<MomentArchiveUiState> = _uiState.asStateFlow()

    init {
        load()
    }

    private fun load() {
        viewModelScope.launch {
            runCatching {
                val artwork = container.database.artworkDao().getByDayKey(dayKey)
                val promptEntity = container.database.dailyPromptDao().getByDayKey(dayKey)
                val ctxSnap = artwork?.captureContextJson?.let {
                    runCatching { json.decodeFromString<app.luminous.core.together.CaptureContextSnapshot>(it) }.getOrNull()
                }
                val promptTitle = when {
                    ctxSnap != null && ctxSnap.promptTitle.isNotBlank() -> ctxSnap.promptTitle
                    promptEntity?.modeRaw == InspirationMode.FREESTYLE.rawValue -> "无题"
                    else -> promptEntity?.title ?: "今日作品"
                }
                val promptTheme = if (promptEntity?.modeRaw == InspirationMode.FREESTYLE.rawValue) {
                    null
                } else {
                    promptEntity?.selectedThemeJson?.let {
                        runCatching { json.decodeFromString<PhotoPrompt>(it) }.getOrNull()
                    }
                }
                val profile = container.catalogSnapshot?.filmPresets
                    ?.firstOrNull { it.id == artwork?.filmPresetId }

                val moment = artwork?.momentJson?.let {
                    runCatching { json.decodeFromString<MomentMetadata>(it) }.getOrNull()
                } ?: artwork?.let {
                    val captured = Instant.ofEpochMilli(it.capturedAtEpochMillis)
                    MomentMetadata(
                        captureTimestampEpochMillis = it.capturedAtEpochMillis,
                        timeZoneIdentifier = ZoneId.systemDefault().id,
                        lunar = LunarPhaseCalculator.calculate(captured),
                        lightPeriod = LightPeriodClassifier.fromLocalTime(captured),
                    )
                }

                val thumbBitmap = if (artwork != null && profile != null) {
                    val bytes = runCatching { container.photoStorage.readThumbnail(artwork.thumbnailName) }.getOrNull()
                    if (bytes != null) {
                        FilmEngine.renderBitmap(
                            imageBytes = bytes,
                            profile = profile,
                            seed = artwork.renderSeed,
                            adjustments = ImageAdjustments(),
                            quality = FilmRenderQuality.Preview(maxDimension = 480, includePaper = true),
                            seasonalParams = moment?.developmentSnapshot?.resolvedRenderParameters,
                        )
                    } else {
                        null
                    }
                } else {
                    null
                }

                val linkedWork = artwork?.workId?.let { container.acrossTimeCoordinator.workForId(it) }
                    ?: container.acrossTimeCoordinator.workForDayKey(dayKey)
                val togetherManifest = if (linkedWork == null) {
                    app.luminous.core.together.TogetherArtworkComposer.manifestForDayKey(
                        context = container.appContext,
                        dayKey = dayKey,
                    )
                } else {
                    null
                }
                val togetherArchive = if (togetherManifest != null) {
                    val filmPresets = container.catalogSnapshot?.filmPresets?.takeIf { it.isNotEmpty() }
                        ?: runCatching { container.assetLoader.loadSnapshot().filmPresets }.getOrDefault(emptyList())
                    val isComposedFormat = togetherManifest.captureFormat == "halfFrame" ||
                        togetherManifest.captureFormat == "doubleExposure"
                    val composedBmp = if (isComposedFormat && togetherManifest.composedOriginalName.isNotBlank()) {
                        runCatching { container.photoStorage.readOriginal(togetherManifest.composedOriginalName) }.getOrNull()?.let {
                            app.luminous.core.imaging.ImageOrientationHelper.decodeOrientedBitmap(it)
                        }
                    } else {
                        null
                    }
                    val f1 = app.luminous.core.together.TogetherArtworkComposer.loadOriginalFrameBytes(togetherManifest.role01OriginalPath)?.let {
                        app.luminous.core.together.TogetherArtworkComposer.renderStyledBitmap(
                            rawBytes = it,
                            metaJson = togetherManifest.role01RenderMeta,
                            filmPresets = filmPresets,
                        )
                    }
                    val f2 = app.luminous.core.together.TogetherArtworkComposer.loadOriginalFrameBytes(togetherManifest.role02OriginalPath)?.let {
                        app.luminous.core.together.TogetherArtworkComposer.renderStyledBitmap(
                            rawBytes = it,
                            metaJson = togetherManifest.role02RenderMeta,
                            filmPresets = filmPresets,
                        )
                    }
                    TogetherArchiveInfo(
                        dayKey = togetherManifest.dayKey,
                        captureFormat = togetherManifest.captureFormat,
                        composedBitmap = composedBmp,
                        role01Bitmap = f1,
                        role02Bitmap = f2,
                        timeDeltaText = TogetherArchiveInfo.computeTimeDelta(
                            togetherManifest.role01ShotAt,
                            togetherManifest.role02ShotAt,
                        ),
                    )
                } else {
                    null
                }
                val chromaSig = container.chromaCoordinator.decode(artwork?.chromaJson)
                MomentArchiveUiState(
                    isLoading = false,
                    dayKey = dayKey,
                    artwork = artwork,
                    promptTitle = linkedWork?.pairedPromptSnapshot?.title ?: promptTitle,
                    promptTheme = promptTheme,
                    filmName = profile?.name,
                    thumbnailBitmap = thumbBitmap,
                    moment = moment,
                    acrossTimeWork = linkedWork,
                    togetherArchive = togetherArchive,
                    chromaSignature = chromaSig,
                )
            }.onSuccess { state ->
                _uiState.value = state
                if (state.artwork != null && state.chromaSignature == null) {
                    viewModelScope.launch {
                        val analyzed = container.chromaCoordinator.analyzeArtworkIfNeeded(dayKey)
                        if (analyzed != null) {
                            _uiState.value = _uiState.value.copy(chromaSignature = analyzed)
                        }
                    }
                }
            }.onFailure { err ->
                _uiState.value = _uiState.value.copy(
                    isLoading = false,
                    errorMessage = err.message ?: "无法读取瞬间档案。",
                )
            }
        }
    }

    fun exportArchiveCard() {
        val current = _uiState.value
        viewModelScope.launch {
            runCatching {
                val jpeg = withContext(Dispatchers.Default) {
                    MomentShareCardRenderer.renderLongCardJpeg(
                        dayKey = current.dayKey,
                        archiveNumber = current.artwork?.archiveNumber,
                        promptTitle = current.promptTitle,
                        filmName = current.filmName,
                        photo = current.thumbnailBitmap,
                        moment = current.moment,
                    )
                }
                container.photoStorage.saveExport(jpeg, "jpg")
            }.onSuccess { file ->
                _uiState.value = _uiState.value.copy(shareFile = file)
            }.onFailure { err ->
                _uiState.value = _uiState.value.copy(errorMessage = err.message)
            }
        }
    }

    fun consumeShareFile() {
        _uiState.value = _uiState.value.copy(shareFile = null)
    }

    class Factory(
        private val container: LuminousAppContainer,
        private val dayKey: String,
    ) : ViewModelProvider.Factory {
        @Suppress("UNCHECKED_CAST")
        override fun <T : ViewModel> create(modelClass: Class<T>): T =
            MomentArchiveViewModel(container, dayKey) as T
    }
}
