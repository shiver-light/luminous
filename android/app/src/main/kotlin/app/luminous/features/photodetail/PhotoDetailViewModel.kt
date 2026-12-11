package app.luminous.features.photodetail

import android.graphics.Bitmap
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import app.luminous.app.LuminousAppContainer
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
    val renderedBitmap: Bitmap? = null,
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
                val prompt = container.database.dailyPromptDao().getByDayKey(dayKey)?.let { entity ->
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
                val profile = container.catalogSnapshot?.filmPresets
                    ?.firstOrNull { it.id == artwork?.filmPresetId }
                    ?: container.catalogSnapshot?.filmPresets?.firstOrNull()

                val initialAdjustments = artwork?.adjustmentsJson?.let {
                    runCatching { json.decodeFromString<ImageAdjustments>(it) }.getOrNull()
                } ?: ImageAdjustments()
                savedAdjustments = initialAdjustments

                val bytes = artwork?.let {
                    runCatching { container.photoStorage.readOriginal(it.originalName) }.getOrNull()
                }
                originalBytes = bytes

                val bitmap = if (bytes != null && profile != null && artwork != null) {
                    FilmEngine.renderBitmap(
                        imageBytes = bytes,
                        profile = profile,
                        seed = artwork.renderSeed,
                        adjustments = initialAdjustments,
                        quality = FilmRenderQuality.Preview(maxDimension = 960, includePaper = true),
                    )
                } else {
                    null
                }

                val moment = artwork?.momentJson?.let {
                    runCatching { json.decodeFromString<MomentMetadata>(it) }.getOrNull()
                }
                PhotoDetailUiState(
                    isLoading = false,
                    dayKey = dayKey,
                    artwork = artwork,
                    prompt = prompt,
                    filmProfile = profile,
                    moment = moment,
                    renderedBitmap = bitmap,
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
        viewModelScope.launch {
            val bitmap = FilmEngine.renderBitmap(
                imageBytes = bytes,
                profile = profile,
                seed = artwork.renderSeed,
                adjustments = adj,
                quality = FilmRenderQuality.Preview(maxDimension = 960, includePaper = true),
            )
            _uiState.value = _uiState.value.copy(renderedBitmap = bitmap)
        }
    }

    fun exportPhoto() {
        val bytes = originalBytes ?: return
        val profile = _uiState.value.filmProfile ?: return
        val artwork = _uiState.value.artwork ?: return
        val adj = _uiState.value.adjustments
        viewModelScope.launch {
            runCatching {
                val jpeg = FilmEngine.renderJpeg(
                    imageBytes = bytes,
                    profile = profile,
                    seed = artwork.renderSeed,
                    adjustments = adj,
                    quality = FilmRenderQuality.FullResolution(includePaper = true),
                ) ?: throw IllegalStateException("导出渲染失败")
                container.photoStorage.saveExport(jpeg, "jpg")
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
