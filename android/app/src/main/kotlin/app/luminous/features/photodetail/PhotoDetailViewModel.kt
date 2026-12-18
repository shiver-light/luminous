package app.luminous.features.photodetail

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import app.luminous.app.LuminousAppContainer
import app.luminous.core.acrosstime.AcrossTimeWork
import app.luminous.core.acrosstime.AcrossTimeWorkState
import app.luminous.core.acrosstime.CaptureFormat
import app.luminous.core.imaging.FilmEngine
import app.luminous.core.imaging.FilmRenderQuality
import app.luminous.core.imaging.ImageAdjustments
import app.luminous.core.storage.SavedPhotoFiles
import app.luminous.core.storage.db.ArtworkEntity
import app.luminous.models.DailyPromptRecord
import app.luminous.models.FilmProfile
import app.luminous.models.MomentMetadata
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.File

data class PhotoDetailUiState(
    val isLoading: Boolean = true,
    val dayKey: String = "",
    val artwork: ArtworkEntity? = null,
    val prompt: DailyPromptRecord? = null,
    val filmProfile: FilmProfile? = null,
    val moment: MomentMetadata? = null,
    val acrossTimeWork: AcrossTimeWork? = null,
    val renderedBitmap: Bitmap? = null,
    val composedFrames: List<Bitmap> = emptyList(),
    val composedFrameLabels: List<String> = emptyList(),
    val adjustments: ImageAdjustments = ImageAdjustments(),
    val canUndo: Boolean = false,
    val canRedo: Boolean = false,
    val isEditing: Boolean = false,
    val isDeleted: Boolean = false,
    val exportFile: File? = null,
    val errorMessage: String? = null,
)

class PhotoDetailViewModel(
    private val container: LuminousAppContainer,
    private val dayKey: String,
) : ViewModel() {
    private val json = Json { ignoreUnknownKeys = true }
    private val undoStack = ArrayDeque<ImageAdjustments>()
    private val redoStack = ArrayDeque<ImageAdjustments>()
    private var originalBytes: ByteArray? = null
    private var savedAdjustments: ImageAdjustments = ImageAdjustments()

    private val _uiState = MutableStateFlow(PhotoDetailUiState(dayKey = dayKey))
    val uiState: StateFlow<PhotoDetailUiState> = _uiState.asStateFlow()

    init {
        load()
    }

    private fun load() {
        viewModelScope.launch {
            runCatching {
                val artwork = container.database.artworkDao().getByDayKey(dayKey)
                val loadedPrompt = container.database.dailyPromptDao().getByDayKey(dayKey)?.let { entity ->
                    val decodedPrompt = entity.selectedThemeJson?.let {
                        runCatching { json.decodeFromString<app.luminous.models.PhotoPrompt>(it) }.getOrNull()
                    } ?: app.luminous.models.PhotoPrompt(
                        id = entity.promptId,
                        title = entity.title,
                        hint = entity.hint,
                    )
                    DailyPromptRecord(
                        dayKey = entity.dayKey,
                        mode = app.luminous.models.InspirationMode.fromRaw(entity.modeRaw),
                        prompt = decodedPrompt,
                        candidates = emptyList(),
                        isConfirmed = entity.confirmedAtEpochMillis != null,
                        createdAtEpochMillis = entity.createdAtEpochMillis,
                    )
                }
                val ctxSnap = artwork?.captureContextJson?.let {
                    runCatching { json.decodeFromString<app.luminous.core.together.CaptureContextSnapshot>(it) }.getOrNull()
                }
                val prompt = if (ctxSnap != null && loadedPrompt != null) {
                    loadedPrompt.copy(prompt = loadedPrompt.prompt.copy(title = ctxSnap.promptTitle))
                } else {
                    loadedPrompt
                }
                val profile = container.catalogSnapshot?.filmPresets
                    ?.firstOrNull { it.id == artwork?.filmPresetId }
                    ?: container.catalogSnapshot?.filmPresets?.firstOrNull()

                val initialAdjustments = artwork?.adjustmentsJson?.let {
                    runCatching { json.decodeFromString<ImageAdjustments>(it) }.getOrNull()
                } ?: ImageAdjustments()
                savedAdjustments = initialAdjustments

                val linkedWork = artwork?.workId?.let { container.acrossTimeCoordinator.workForId(it) }
                    ?: container.acrossTimeCoordinator.workForDayKey(dayKey)
                val imageNameToLoad = if (linkedWork?.state == AcrossTimeWorkState.COMPLETED) {
                    linkedWork.finalImageName ?: artwork?.originalName
                } else {
                    artwork?.originalName
                }
                val bytes = imageNameToLoad?.let { name ->
                    runCatching { container.photoStorage.readOriginal(name) }.getOrNull()
                }
                originalBytes = bytes

                val moment = artwork?.momentJson?.let {
                    runCatching { json.decodeFromString<MomentMetadata>(it) }.getOrNull()
                }
                val togetherManifest = if (linkedWork == null) {
                    app.luminous.core.together.TogetherArtworkComposer.manifestForDayKey(
                        context = container.appContext,
                        dayKey = dayKey,
                    )
                } else {
                    null
                }
                val isComposedTogether = app.luminous.core.together.TogetherCaptureMode.parse(togetherManifest?.captureFormat)?.isComposedFormat == true
                val bitmap = if (bytes != null && (linkedWork?.state == AcrossTimeWorkState.COMPLETED || isComposedTogether)) {
                    app.luminous.core.imaging.ImageOrientationHelper.decodeOrientedBitmap(bytes)
                } else if (bytes != null && profile != null && artwork != null) {
                    FilmEngine.renderBitmap(
                        imageBytes = bytes,
                        profile = profile,
                        seed = artwork.renderSeed,
                        adjustments = initialAdjustments,
                        quality = FilmRenderQuality.Preview(maxDimension = 960, includePaper = true),
                        seasonalParams = moment?.developmentSnapshot?.resolvedRenderParameters,
                    )
                } else {
                    null
                }
                val framePair = if (togetherManifest != null && bitmap != null) {
                    val filmPresets = container.catalogSnapshot?.filmPresets?.takeIf { it.isNotEmpty() }
                        ?: runCatching { container.assetLoader.loadSnapshot().filmPresets }.getOrDefault(emptyList())
                    val myUserId = container.togetherCoordinator.uiState.value.currentUserId
                    val localFallbackMeta = if (artwork != null) {
                        app.luminous.core.together.TogetherPhotoRenderMeta(
                            filmPresetId = artwork.filmPresetId,
                            renderSeed = artwork.renderSeed,
                            seasonalParams = moment?.developmentSnapshot?.resolvedRenderParameters,
                        ).encodeCompactJson()
                    } else {
                        null
                    }
                    val meta01 = if (app.luminous.core.together.TogetherPhotoRenderMeta.decode(togetherManifest.role01RenderMeta) != null) {
                        togetherManifest.role01RenderMeta
                    } else if (myUserId != null && togetherManifest.role01UserId == myUserId) {
                        localFallbackMeta
                    } else {
                        togetherManifest.role01RenderMeta
                    }
                    val meta02 = if (app.luminous.core.together.TogetherPhotoRenderMeta.decode(togetherManifest.role02RenderMeta) != null) {
                        togetherManifest.role02RenderMeta
                    } else if (myUserId != null && togetherManifest.role02UserId == myUserId) {
                        localFallbackMeta
                    } else {
                        togetherManifest.role02RenderMeta
                    }
                    val f1Bytes = app.luminous.core.together.TogetherArtworkComposer.loadOriginalFrameBytes(togetherManifest.role01OriginalPath)
                    val f2Bytes = app.luminous.core.together.TogetherArtworkComposer.loadOriginalFrameBytes(togetherManifest.role02OriginalPath)
                    val f1 = f1Bytes?.let {
                        app.luminous.core.together.TogetherArtworkComposer.renderStyledBitmap(
                            rawBytes = it,
                            metaJson = meta01,
                            filmPresets = filmPresets,
                        )
                    }
                    val f2 = f2Bytes?.let {
                        app.luminous.core.together.TogetherArtworkComposer.renderStyledBitmap(
                            rawBytes = it,
                            metaJson = meta02,
                            filmPresets = filmPresets,
                        )
                    }
                    if (f1 != null && f2 != null) {
                        if (isComposedTogether) {
                            listOf(bitmap, f1, f2) to listOf("01 共同作品", "02 第一张原片", "03 第二张原片")
                        } else {
                            val mineIsRole02 = (myUserId != null && togetherManifest.role02UserId == myUserId)
                            val myBmp = if (mineIsRole02) f2 else f1
                            val partnerBmp = if (mineIsRole02) f1 else f2
                            listOf(myBmp, partnerBmp) to listOf("01 / ME", "02 / YOU")
                        }
                    } else {
                        emptyList<Bitmap>() to emptyList()
                    }
                } else {
                    emptyList<Bitmap>() to emptyList()
                }
                val composedFrames = framePair.first
                val composedFrameLabels = framePair.second
                PhotoDetailUiState(
                    isLoading = false,
                    dayKey = dayKey,
                    artwork = artwork,
                    prompt = prompt,
                    filmProfile = profile,
                    moment = moment,
                    acrossTimeWork = linkedWork,
                    renderedBitmap = bitmap,
                    composedFrames = composedFrames,
                    composedFrameLabels = composedFrameLabels,
                    adjustments = initialAdjustments,
                )
            }.onSuccess { state ->
                _uiState.value = state
            }.onFailure { err ->
                _uiState.value = _uiState.value.copy(
                    isLoading = false,
                    errorMessage = err.message ?: "无法加载作品详情。",
                )
            }
        }
    }

    fun startEditing() {
        undoStack.clear()
        redoStack.clear()
        _uiState.value = _uiState.value.copy(isEditing = true, canUndo = false, canRedo = false)
    }

    fun updateAdjustments(next: ImageAdjustments) {
        val current = _uiState.value.adjustments
        if (current == next) return
        undoStack.addLast(current)
        redoStack.clear()
        applyAdjustments(next)
    }

    fun undo() {
        val prev = undoStack.removeLastOrNull() ?: return
        redoStack.addLast(_uiState.value.adjustments)
        applyAdjustments(prev)
    }

    fun redo() {
        val next = redoStack.removeLastOrNull() ?: return
        undoStack.addLast(_uiState.value.adjustments)
        applyAdjustments(next)
    }

    fun cancelEditing() {
        undoStack.clear()
        redoStack.clear()
        _uiState.value = _uiState.value.copy(isEditing = false, canUndo = false, canRedo = false)
        applyAdjustments(savedAdjustments)
    }

    fun saveEditing() {
        val adj = _uiState.value.adjustments
        viewModelScope.launch {
            runCatching {
                container.database.artworkDao().updateAdjustments(dayKey, json.encodeToString(adj))
                savedAdjustments = adj
                undoStack.clear()
                redoStack.clear()
                _uiState.value = _uiState.value.copy(isEditing = false, canUndo = false, canRedo = false)
            }.onFailure { err ->
                _uiState.value = _uiState.value.copy(errorMessage = err.message)
            }
        }
    }

    private fun applyAdjustments(adj: ImageAdjustments) {
        _uiState.value = _uiState.value.copy(
            adjustments = adj,
            canUndo = undoStack.isNotEmpty(),
            canRedo = redoStack.isNotEmpty(),
        )
        val bytes = originalBytes ?: return
        val profile = _uiState.value.filmProfile ?: return
        val artwork = _uiState.value.artwork ?: return
        val seasonalParams = _uiState.value.moment?.developmentSnapshot?.resolvedRenderParameters
        viewModelScope.launch {
            val bitmap = FilmEngine.renderBitmap(
                imageBytes = bytes,
                profile = profile,
                seed = artwork.renderSeed,
                adjustments = adj,
                quality = FilmRenderQuality.Preview(maxDimension = 960, includePaper = true),
                seasonalParams = seasonalParams,
            )
            _uiState.value = _uiState.value.copy(renderedBitmap = bitmap)
        }
    }

    fun exportPhoto() {
        val bytes = originalBytes ?: return
        val profile = _uiState.value.filmProfile ?: return
        val artwork = _uiState.value.artwork ?: return
        val adj = _uiState.value.adjustments
        val seasonalParams = _uiState.value.moment?.developmentSnapshot?.resolvedRenderParameters
        viewModelScope.launch {
            runCatching {
                val work = _uiState.value.acrossTimeWork
                if (work?.state == AcrossTimeWorkState.COMPLETED) {
                    val d1 = work.firstCaptureDate.replace("-", "")
                    val d2 = (work.secondCaptureDate ?: dayKey).replace("-", "")
                    val prefix = if (work.format == CaptureFormat.HALF_FRAME) "Luminous_HalfFrame" else "Luminous_DoubleExposure"
                    container.photoStorage.saveExport(bytes, "jpg", "${prefix}_${d1}_${d2}")
                } else {
                    val jpeg = FilmEngine.renderJpeg(
                        imageBytes = bytes,
                        profile = profile,
                        seed = artwork.renderSeed,
                        adjustments = adj,
                        quality = FilmRenderQuality.FullResolution(includePaper = true),
                        seasonalParams = seasonalParams,
                    ) ?: throw IllegalStateException("导出渲染失败")
                    container.photoStorage.saveExport(jpeg, "jpg")
                }
            }.onSuccess { file ->
                _uiState.value = _uiState.value.copy(exportFile = file, errorMessage = null)
            }.onFailure { err ->
                _uiState.value = _uiState.value.copy(errorMessage = err.message)
            }
        }
    }

    fun consumeExportFile() {
        _uiState.value = _uiState.value.copy(exportFile = null)
    }

    fun deletePhoto() {
        val artwork = _uiState.value.artwork ?: return
        viewModelScope.launch {
            runCatching {
                container.photoStorage.delete(
                    SavedPhotoFiles(artwork.originalName, artwork.thumbnailName),
                )
                container.database.artworkDao().markDeleted(dayKey, container.clock.now().toEpochMilli())
                container.shutterGate.markDeleted(dayKey)
            }.onSuccess {
                _uiState.value = _uiState.value.copy(isDeleted = true)
            }.onFailure { err ->
                _uiState.value = _uiState.value.copy(errorMessage = err.message)
            }
        }
    }

    class Factory(
        private val container: LuminousAppContainer,
        private val dayKey: String,
    ) : ViewModelProvider.Factory {
        @Suppress("UNCHECKED_CAST")
        override fun <T : ViewModel> create(modelClass: Class<T>): T =
            PhotoDetailViewModel(container, dayKey) as T
    }
}
