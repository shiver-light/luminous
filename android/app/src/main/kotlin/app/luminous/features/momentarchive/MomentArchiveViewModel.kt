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
                val togetherState = container.togetherCoordinator.uiState.value
                val togetherSession = togetherState.togetherSession
                val togetherTitle = if (togetherState.isPaired &&
                    togetherSession?.sessionDate == dayKey &&
                    (togetherState.isTogetherScope || togetherSession.userAShotAt != null || togetherSession.userBShotAt != null)
                ) {
                    container.togetherCoordinator.currentAssignment()?.fullTitle?.takeIf { it.isNotBlank() }
                } else {
                    null
                }
                val promptTitle = when {
                    togetherTitle != null -> togetherTitle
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
