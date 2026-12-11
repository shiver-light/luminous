package app.luminous.features.home

import android.graphics.Bitmap
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import app.luminous.app.LuminousAppContainer
import app.luminous.core.imaging.FilmEngine
import app.luminous.core.imaging.FilmRenderQuality
import app.luminous.core.imaging.ImageAdjustments
import app.luminous.core.shutter.ShutterSnapshot
import app.luminous.core.shutter.ShutterState
import app.luminous.core.storage.SharedCatalogSnapshot
import app.luminous.core.storage.db.ArtworkEntity
import app.luminous.models.DailyPromptRecord
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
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
    val revealedBitmap: Bitmap? = null,
    val catalogSnapshot: SharedCatalogSnapshot? = null,
    val errorMessage: String? = null,
) {
    val canOpenCamera: Boolean
        get() = shutter == null && dailyPrompt?.let {
            it.mode != app.luminous.models.InspirationMode.CHOICE || it.isConfirmed
        } == true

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
    private val json = Json { ignoreUnknownKeys = true }
    private val _uiState = MutableStateFlow(HomeUiState())
    val uiState: StateFlow<HomeUiState> = _uiState.asStateFlow()

    init {
        refresh()
    }

    fun refresh() {
        viewModelScope.launch {
            runCatching {
                container.shutterGate.recover(container.database.artworkDao())
                val key = container.dayKeys.key(container.clock.now())
                val prompt = container.promptService.today()
                val shutter = container.shutterGate.record(key)
                val artwork = container.database.artworkDao().getByDayKey(key)
                val revealedBitmap = if (shutter?.state == ShutterState.REVEALED && artwork != null && artwork.deletedAtEpochMillis == null) {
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
                        )
                    } else {
                        null
                    }
                } else {
                    null
                }
                HomeUiState(
                    isLoading = false,
                    dayKey = key,
                    dailyPrompt = prompt,
                    shutter = shutter,
                    artwork = artwork,
                    revealedBitmap = revealedBitmap,
                    catalogSnapshot = container.catalogSnapshot,
                    errorMessage = null,
                )
            }.onSuccess { state ->
                _uiState.value = state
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
