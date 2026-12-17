package app.luminous.features.home

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import app.luminous.app.LuminousAppContainer
import app.luminous.core.acrosstime.AcrossTimeWork
import app.luminous.core.acrosstime.AcrossTimeWorkState
import app.luminous.core.acrosstime.CaptureFormat
import app.luminous.core.acrosstime.HalfFrameRenderer
import app.luminous.core.acrosstime.PairedDailySelection
import app.luminous.core.chroma.ChromaSignature
import app.luminous.core.imaging.FilmEngine
import app.luminous.core.imaging.FilmRenderQuality
import app.luminous.core.imaging.ImageAdjustments
import app.luminous.core.shutter.ShutterSnapshot
import app.luminous.core.shutter.ShutterState
import app.luminous.core.storage.SharedCatalogSnapshot
import app.luminous.core.storage.db.ArtworkEntity
import app.luminous.models.DailyPromptRecord
import app.luminous.models.MomentMetadata
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.serialization.json.Json
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

data class HomeUiState(
    val isLoading: Boolean = true,
    val dayKey: String = "",
    val dailyPrompt: DailyPromptRecord? = null,
    val shutter: ShutterSnapshot? = null,
    val artwork: ArtworkEntity? = null,
    val moment: MomentMetadata? = null,
    val revealedBitmap: Bitmap? = null,
    val chromaSignature: ChromaSignature? = null,
    val unfinishedHalfFrameBitmap: Bitmap? = null,
    val captureFormat: CaptureFormat = CaptureFormat.SINGLE,
    val activeAcrossTimeWork: AcrossTimeWork? = null,
    val pairedSelection: PairedDailySelection? = null,
    val catalogSnapshot: SharedCatalogSnapshot? = null,
    val errorMessage: String? = null,
) {
    val isFormatLocked: Boolean
        get() = activeAcrossTimeWork != null ||
            shutter != null ||
            (captureFormat.isAcrossTime &&
                dailyPrompt?.mode == app.luminous.models.InspirationMode.CHOICE &&
                pairedSelection?.confirmed == true)

    val canOpenCamera: Boolean
        get() = shutter == null && (
            if (activeAcrossTimeWork != null) true
            else if (captureFormat.isAcrossTime) {
                dailyPrompt?.mode != app.luminous.models.InspirationMode.CHOICE || pairedSelection?.confirmed == true
            } else {
                dailyPrompt?.let {
                    it.mode != app.luminous.models.InspirationMode.CHOICE || it.isConfirmed
                } == true
            }
        )

    val revealTimeLabel: String?
        get() = artwork?.let {
            Instant.ofEpochMilli(it.revealAtEpochMillis)
                .atZone(ZoneId.systemDefault())
                .toLocalTime()
                .format(DateTimeFormatter.ofPattern("HH:mm"))
        }

    val isPendingReveal: Boolean
        get() = shutter?.state == ShutterState.PENDING_REVEAL
}

class HomeViewModel(private val container: LuminousAppContainer) : ViewModel() {
    val catalogPrompts: List<app.luminous.models.PhotoPrompt> by lazy {
        container.assetLoader.loadPrompts()
    }

    fun pairedPromptsFor(format: app.luminous.core.acrosstime.CaptureFormat): List<app.luminous.core.acrosstime.PairedPrompt> =
        container.pairedPromptRepository.promptsFor(format)
    private val json = Json { ignoreUnknownKeys = true }
    private val _uiState = MutableStateFlow(HomeUiState())
    val uiState: StateFlow<HomeUiState> = _uiState.asStateFlow()

    init {
        refresh()
    }

    fun selectCaptureFormat(format: CaptureFormat) {
        if (_uiState.value.isFormatLocked) return
        viewModelScope.launch {
            container.preferences.setCaptureFormat(format)
            refresh()
        }
    }

    fun confirmPairedChoice(promptId: String) {
        viewModelScope.launch {
            val key = _uiState.value.dayKey.ifEmpty { container.dayKeys.key(container.clock.now()) }
            val format = _uiState.value.captureFormat
            val updated = container.pairedPromptRepository.confirmChoice(key, format, promptId)
            _uiState.value = _uiState.value.copy(pairedSelection = updated, errorMessage = null)
        }
    }

    fun finalizeUnfinishedAsSingle() {
        val work = _uiState.value.activeAcrossTimeWork ?: return
        viewModelScope.launch {
            runCatching {
                container.acrossTimeCoordinator.finalizeAsSingle(work.workID, container.clock.now().toEpochMilli())
                container.preferences.setCaptureFormat(CaptureFormat.SINGLE)
            }.onSuccess {
                refresh()
            }.onFailure { err ->
                _uiState.value = _uiState.value.copy(errorMessage = err.message ?: "保留单幅作品失败。")
            }
        }
    }

    fun refresh() {
        viewModelScope.launch {
            runCatching {
                container.shutterGate.recover(container.database.artworkDao())
                val now = container.clock.now()
                val nowMillis = now.toEpochMilli()
                val key = container.dayKeys.key(now)
                val prompt = container.promptService.today()
                val pendingWork = container.acrossTimeCoordinator.activePendingWork(key, nowMillis)
                val captureFormat = pendingWork?.format ?: container.preferences.settingsFlow.first().captureFormat
                val pairedSelection = if (pendingWork == null && captureFormat.isAcrossTime) {
                    container.pairedPromptRepository.selection(key, captureFormat, prompt.mode)
                } else {
                    null
                }
                val shutter = container.shutterGate.record(key)
                val artwork = container.database.artworkDao().getByDayKey(key)
                val linkedWork = artwork?.workId?.let { container.acrossTimeCoordinator.workForId(it) }
                    ?: container.acrossTimeCoordinator.workForDayKey(key)
                val momentMeta = artwork?.momentJson?.let {
                    runCatching { json.decodeFromString<MomentMetadata>(it) }.getOrNull()
                }
                val revealedBitmap = if (shutter?.state == ShutterState.REVEALED && artwork != null && artwork.deletedAtEpochMillis == null) {
                    if (linkedWork?.state == AcrossTimeWorkState.COMPLETED) {
                        val thumbName = linkedWork.finalThumbnailName ?: linkedWork.finalImageName ?: artwork.thumbnailName
                        val bytes = runCatching { container.photoStorage.readThumbnail(thumbName) }.getOrNull()
                            ?: runCatching { container.photoStorage.readOriginal(linkedWork.finalImageName ?: artwork.originalName) }.getOrNull()
                        bytes?.let { BitmapFactory.decodeByteArray(it, 0, it.size) }
                    } else {
                        val bytes = runCatching { container.photoStorage.readThumbnail(artwork.thumbnailName) }.getOrNull()
                        val profile = container.catalogSnapshot?.filmPresets?.firstOrNull { it.id == artwork.filmPresetId }
                        val adj = artwork.adjustmentsJson?.let {
                            runCatching { json.decodeFromString<ImageAdjustments>(it) }.getOrNull()
                        } ?: ImageAdjustments()
                        if (bytes != null && profile != null) {
                            FilmEngine.renderBitmap(
                                imageBytes = bytes,
                                profile = profile,
                                seed = artwork.renderSeed,
                                adjustments = adj,
                                quality = FilmRenderQuality.Preview(maxDimension = 720, includePaper = true),
                                seasonalParams = momentMeta?.developmentSnapshot?.resolvedRenderParameters,
                            )
                        } else {
                            null
                        }
                    }
                } else {
                    null
                }
                val unfinishedHalfFrameBitmap = if (pendingWork != null &&
                    pendingWork.format == CaptureFormat.HALF_FRAME &&
                    pendingWork.firstCapture != null &&
                    nowMillis >= pendingWork.firstCapture.revealAtEpochMillis
                ) {
                    val first = pendingWork.firstCapture
                    val firstBytes = runCatching { container.photoStorage.readOriginal(first.sourceImageName) }.getOrNull()
                    val profile = pendingWork.filmProfileID?.let { pid ->
                        container.catalogSnapshot?.filmPresets?.firstOrNull { it.id == pid }
                    }
                    if (firstBytes != null) {
                        val fmt = DateTimeFormatter.ofPattern("MMM dd", java.util.Locale.ENGLISH)
                        val label = Instant.ofEpochMilli(first.capturedAtEpochMillis).atZone(ZoneId.systemDefault()).format(fmt).uppercase()
                        HalfFrameRenderer.renderBitmap(
                            firstBytes = firstBytes,
                            secondBytes = null,
                            profile = profile,
                            firstSeed = first.filmSeed ?: 1L,
                            secondSeed = 2L,
                            firstSeasonalParams = first.developmentSnapshot?.resolvedRenderParameters,
                            secondSeasonalParams = null,
                            firstDateLabel = label,
                            secondDateLabel = null,
                            isFullResolution = false,
                        )
                    } else {
                        null
                    }
                } else {
                    null
                }
                val chromaSig = if (shutter?.state == ShutterState.REVEALED && artwork != null && artwork.deletedAtEpochMillis == null) {
                    container.chromaCoordinator.decode(artwork.chromaJson)
                } else {
                    null
                }
                HomeUiState(
                    isLoading = false,
                    dayKey = key,
                    dailyPrompt = prompt,
                    shutter = shutter,
                    artwork = artwork,
                    moment = momentMeta,
                    revealedBitmap = revealedBitmap,
                    chromaSignature = chromaSig,
                    unfinishedHalfFrameBitmap = unfinishedHalfFrameBitmap,
                    captureFormat = captureFormat,
                    activeAcrossTimeWork = pendingWork,
                    pairedSelection = pairedSelection,
                    catalogSnapshot = container.catalogSnapshot,
                    errorMessage = null,
                )
            }.onSuccess { state ->
                _uiState.value = state
                if (state.shutter?.state == ShutterState.REVEALED && state.chromaSignature == null && state.dayKey.isNotEmpty()) {
                    viewModelScope.launch {
                        val analyzed = container.chromaCoordinator.analyzeArtworkIfNeeded(state.dayKey)
                        if (analyzed != null && _uiState.value.dayKey == state.dayKey) {
                            _uiState.value = _uiState.value.copy(chromaSignature = analyzed)
                        }
                    }
                }
            }.onFailure { err ->
                _uiState.value = _uiState.value.copy(
                    isLoading = false,
                    errorMessage = err.message ?: "无法加载今日灵光。",
                )
            }
        }
    }

    fun confirmChoice(promptId: String) {
        viewModelScope.launch {
            runCatching {
                container.promptService.confirmChoice(promptId)
            }.onSuccess { updated ->
                _uiState.value = _uiState.value.copy(dailyPrompt = updated, errorMessage = null)
            }.onFailure { err ->
                _uiState.value = _uiState.value.copy(errorMessage = err.message)
            }
        }
    }

    class Factory(private val container: LuminousAppContainer) : ViewModelProvider.Factory {
        @Suppress("UNCHECKED_CAST")
        override fun <T : ViewModel> create(modelClass: Class<T>): T = HomeViewModel(container) as T
    }
}
