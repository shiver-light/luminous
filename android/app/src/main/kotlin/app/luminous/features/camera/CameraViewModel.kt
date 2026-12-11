package app.luminous.features.camera

import android.location.Location
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import app.luminous.app.LuminousAppContainer
import app.luminous.core.archive.ExifExtractor
import app.luminous.core.archive.LightPeriodClassifier
import app.luminous.core.archive.LunarPhaseCalculator
import app.luminous.core.archive.SolarPositionCalculator
import app.luminous.core.camera.CameraXController
import app.luminous.core.development.RevealScheduleCalculator
import app.luminous.core.shutter.ShutterException
import app.luminous.core.shutter.ShutterState
import app.luminous.core.storage.db.ArtworkEntity
import app.luminous.models.AmbientLightMetadata
import app.luminous.models.CameraOrientationMetadata
import app.luminous.models.DailyPromptRecord
import app.luminous.models.FilmProfile
import app.luminous.models.LightPeriodSource
import app.luminous.models.LocationMetadata
import app.luminous.models.MomentMetadata
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.time.ZoneId
import kotlin.random.Random

data class CameraUiState(
    val isLoading: Boolean = true,
    val dailyPrompt: DailyPromptRecord? = null,
    val todayShutterState: ShutterState? = null,
    val filmPresets: List<FilmProfile> = emptyList(),
    val selectedFilmId: String = "polaroid_sx70",
    val shutterHintText: String = "今日唯一快门 · 即时显影",
    val shutterWarningEnabled: Boolean = false,
    val isCapturing: Boolean = false,
    val statusMessage: String? = null,
    val captureCompleted: Boolean = false,
) {
    val selectedFilm: FilmProfile?
        get() = filmPresets.firstOrNull { it.id == selectedFilmId } ?: filmPresets.firstOrNull()
}

class CameraViewModel(private val container: LuminousAppContainer) : ViewModel() {
    private val json = Json { ignoreUnknownKeys = true }
    private val _uiState = MutableStateFlow(
        CameraUiState(
            filmPresets = container.catalogSnapshot?.filmPresets ?: emptyList(),
        ),
    )
    val uiState: StateFlow<CameraUiState> = _uiState.asStateFlow()

    init {
        refresh()
    }

    fun refresh() {
        viewModelScope.launch {
            runCatching {
                val key = container.dayKeys.key(container.clock.now())
                val prompt = container.promptService.today()
                val shutter = container.shutterGate.record(key)
                val settings = container.preferences.currentSettings()
                val hintText = if (settings.developmentMode == app.luminous.core.storage.DevelopmentMode.DELAYED) {
                    val schedule = RevealScheduleCalculator.calculate(
                        capturedAt = container.clock.now(),
                        mode = settings.developmentMode,
                        revealHour = settings.revealHour,
                        revealMinute = settings.revealMinute,
                    )
                    if (schedule.isPendingReveal) {
                        String.format("今日唯一快门 · %02d:%02d 显影", settings.revealHour, settings.revealMinute)
                    } else {
                        "今日唯一快门 · 即时显影"
                    }
                } else {
                    "今日唯一快门 · 即时显影"
                }
                _uiState.value.copy(
                    isLoading = false,
                    dailyPrompt = prompt,
                    todayShutterState = shutter?.state,
                    selectedFilmId = settings.defaultFilmPresetId,
                    shutterHintText = hintText,
                    shutterWarningEnabled = settings.shutterWarning,
                    statusMessage = null,
                )
            }.onSuccess { updated ->
                _uiState.value = updated
            }.onFailure { err ->
                _uiState.value = _uiState.value.copy(
                    isLoading = false,
                    statusMessage = err.message ?: "无法初始化相机状态。",
                )
            }
        }
    }

    fun selectFilm(presetId: String) {
        _uiState.value = _uiState.value.copy(selectedFilmId = presetId)
    }

    fun takePhoto(
        cameraController: CameraXController,
        orientationSnapshot: CameraOrientationMetadata? = null,
        ambientLightSnapshot: AmbientLightMetadata? = null,
        locationSnapshot: Location? = null,
    ) {
        val current = _uiState.value
        if (current.isCapturing || current.todayShutterState != null) return

        _uiState.value = current.copy(isCapturing = true, statusMessage = null)
        viewModelScope.launch {
            var claimedDayKey: String? = null
            try {
                val (snapshot, bytes) = container.shutterGate.capture(cameraController)
                claimedDayKey = snapshot.dayKey

                val saved = container.photoStorage.save(bytes)
                val settings = container.preferences.currentSettings()
                val schedule = RevealScheduleCalculator.calculate(
                    capturedAt = snapshot.consumedAt,
                    mode = settings.developmentMode,
                    revealHour = settings.revealHour,
                    revealMinute = settings.revealMinute,
                )

                val selectedFilm = _uiState.value.selectedFilm
                val nextArchiveNo = (container.database.artworkDao().maxArchiveNumber() ?: 0) + 1
                val zoneId = ZoneId.systemDefault()
                val solar = locationSnapshot?.let { loc ->
                    SolarPositionCalculator.calculate(
                        instant = snapshot.consumedAt,
                        latitude = loc.latitude,
                        longitude = loc.longitude,
                        zoneId = zoneId,
                    )
                }
                val locationMeta = locationSnapshot?.let { loc ->
                    LocationMetadata(
                        latitude = loc.latitude,
                        longitude = loc.longitude,
                        altitudeMeters = if (loc.hasAltitude()) loc.altitude else null,
                        horizontalAccuracyMeters = if (loc.hasAccuracy()) loc.accuracy.toDouble() else null,
                        sampledAtEpochMillis = loc.time,
                    )
                }
                val moment = MomentMetadata(
                    captureTimestampEpochMillis = snapshot.consumedAt.toEpochMilli(),
                    timeZoneIdentifier = zoneId.id,
                    orientation = orientationSnapshot,
                    lunar = LunarPhaseCalculator.calculate(snapshot.consumedAt),
                    lightPeriod = solar?.lightPeriod ?: LightPeriodClassifier.fromLocalTime(snapshot.consumedAt, zoneId),
                    lightPeriodSource = if (solar != null) {
                        LightPeriodSource.SOLAR_ELEVATION
                    } else {
                        LightPeriodSource.LOCAL_TIME_ESTIMATE
                    },
                    solar = solar,
                    ambientLight = ambientLightSnapshot,
                    location = locationMeta,
                    exif = ExifExtractor.extract(bytes),
                )
                val artwork = ArtworkEntity(
                    dayKey = snapshot.dayKey,
                    originalName = saved.originalName,
                    thumbnailName = saved.thumbnailName,
                    capturedAtEpochMillis = snapshot.consumedAt.toEpochMilli(),
                    revealAtEpochMillis = schedule.revealAt.toEpochMilli(),
                    filmPresetId = selectedFilm?.id ?: settings.defaultFilmPresetId,
                    paperTemplateId = selectedFilm?.paperTemplate?.id ?: "classic",
                    renderSeed = Random.nextLong(1L, Long.MAX_VALUE),
                    archiveNumber = nextArchiveNo,
                    momentJson = json.encodeToString(moment),
                )
                container.database.artworkDao().insert(artwork)
                container.shutterGate.markSaved(snapshot.dayKey, pendingReveal = schedule.isPendingReveal)

                if (schedule.isPendingReveal) {
                    container.revealScheduler.schedule(
                        dayKey = snapshot.dayKey,
                        revealAt = schedule.revealAt,
                        now = container.clock.now(),
                    )
                }

                _uiState.value = _uiState.value.copy(
                    isCapturing = false,
                    todayShutterState = if (schedule.isPendingReveal) ShutterState.PENDING_REVEAL else ShutterState.REVEALED,
                    captureCompleted = true,
                )
            } catch (e: ShutterException.CameraUnavailable) {
                _uiState.value = _uiState.value.copy(isCapturing = false, statusMessage = e.message)
            } catch (e: ShutterException.PromptNotSelected) {
                _uiState.value = _uiState.value.copy(isCapturing = false, statusMessage = e.message)
            } catch (e: ShutterException.AlreadyUsed) {
                _uiState.value = _uiState.value.copy(isCapturing = false, statusMessage = e.message)
            } catch (t: Throwable) {
                if (claimedDayKey != null) {
                    runCatching { container.shutterGate.markFailed(claimedDayKey, "storageOrDb") }
                }
                _uiState.value = _uiState.value.copy(
                    isCapturing = false,
                    todayShutterState = if (claimedDayKey != null) ShutterState.FAILED_CONSUMED else _uiState.value.todayShutterState,
                    statusMessage = t.message ?: "快门已按下，但照片未能成功保存。",
                )
            }
        }
    }

    class Factory(private val container: LuminousAppContainer) : ViewModelProvider.Factory {
        @Suppress("UNCHECKED_CAST")
        override fun <T : ViewModel> create(modelClass: Class<T>): T = CameraViewModel(container) as T
    }
}
