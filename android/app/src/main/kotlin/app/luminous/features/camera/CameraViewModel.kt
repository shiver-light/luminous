package app.luminous.features.camera

import android.graphics.Bitmap
import android.location.Location
import app.luminous.core.acrosstime.AcrossTimeCoordinator
import app.luminous.core.acrosstime.AcrossTimeIntervalType
import app.luminous.core.acrosstime.AcrossTimeWork
import app.luminous.core.acrosstime.AcrossTimeWorkState
import app.luminous.core.acrosstime.CaptureFormat
import app.luminous.core.acrosstime.CaptureRecordSnapshot
import app.luminous.core.acrosstime.DoubleExposurePreviewMode
import app.luminous.core.acrosstime.DoubleExposureRenderer
import app.luminous.core.acrosstime.HalfFrameRenderer
import app.luminous.core.acrosstime.PairedDailySelection
import app.luminous.core.imaging.ImageOrientationHelper
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import app.luminous.app.LuminousAppContainer
import app.luminous.core.archive.ExifExtractor
import app.luminous.core.archive.LightPeriodClassifier
import app.luminous.core.archive.LunarPhaseCalculator
import app.luminous.core.archive.SolarPositionCalculator
import app.luminous.core.seasonal.SeasonalDevelopmentMode
import app.luminous.core.seasonal.TemperatureDevelopmentEngine
import app.luminous.core.seasonal.TemperatureProvider
import app.luminous.core.seasonal.TemperatureResponseProfile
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
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.util.UUID
import kotlin.random.Random

data class CameraUiState(
    val isLoading: Boolean = true,
    val dailyPrompt: DailyPromptRecord? = null,
    val todayShutterState: ShutterState? = null,
    val filmPresets: List<FilmProfile> = emptyList(),
    val selectedFilmId: String = "polaroid_sx70",
    val shutterHintText: String = "今日唯一快门 · 即时显影",
    val shutterWarningEnabled: Boolean = false,
    val seasonalDevelopmentMode: SeasonalDevelopmentMode = SeasonalDevelopmentMode.NATURAL,
    val captureFormat: CaptureFormat = CaptureFormat.SINGLE,
    val activeAcrossTimeWork: AcrossTimeWork? = null,
    val pairedSelection: PairedDailySelection? = null,
    val firstFrameReferenceBitmap: Bitmap? = null,
    val doubleExposurePreviewMode: DoubleExposurePreviewMode = DoubleExposurePreviewMode.GHOST,
    val isCapturing: Boolean = false,
    val statusMessage: String? = null,
    val captureCompleted: Boolean = false,
) {
    val selectedFilm: FilmProfile?
        get() = filmPresets.firstOrNull { it.id == selectedFilmId } ?: filmPresets.firstOrNull()

    val isFormatLocked: Boolean
        get() = activeAcrossTimeWork != null ||
            todayShutterState != null ||
            (captureFormat.isAcrossTime &&
                dailyPrompt?.mode == app.luminous.models.InspirationMode.CHOICE &&
                pairedSelection?.confirmed == true)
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
                val now = container.clock.now()
                val key = container.dayKeys.key(now)
                val prompt = container.promptService.today()
                val shutter = container.shutterGate.record(key)
                val settings = container.preferences.currentSettings()
                val pendingWork = container.acrossTimeCoordinator.activePendingWork(key, now.toEpochMilli())
                val effectiveFormat = pendingWork?.format ?: settings.captureFormat
                val effectiveFilmId = pendingWork?.filmProfileID ?: settings.defaultFilmPresetId
                val pairedSel = if (pendingWork == null && effectiveFormat.isAcrossTime) {
                    container.pairedPromptRepository.selection(key, effectiveFormat, settings.inspirationMode)
                } else null

                var refBitmap: Bitmap? = null
                if (pendingWork?.state == AcrossTimeWorkState.READY_FOR_SECOND) {
                    val first = pendingWork.firstCapture
                    if (first != null && now.toEpochMilli() >= first.revealAtEpochMillis) {
                        val firstBytes = runCatching { container.photoStorage.readOriginal(first.sourceImageName) }.getOrNull()
                        if (firstBytes != null) {
                            refBitmap = ImageOrientationHelper.decodeOrientedBitmap(firstBytes)
                        }
                    }
                }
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
                    seasonalDevelopmentMode = settings.seasonalDevelopmentMode,
                    captureFormat = effectiveFormat,
                    activeAcrossTimeWork = pendingWork,
                    pairedSelection = pairedSel,
                    firstFrameReferenceBitmap = refBitmap,
                    selectedFilmId = effectiveFilmId,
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
        if (_uiState.value.activeAcrossTimeWork != null) return
        _uiState.value = _uiState.value.copy(selectedFilmId = presetId)
    }

    fun selectCaptureFormat(format: CaptureFormat) {
        if (_uiState.value.isFormatLocked) return
        viewModelScope.launch {
            container.preferences.setCaptureFormat(format)
            refresh()
        }
    }

    fun toggleDoubleExposurePreviewMode() {
        _uiState.value = _uiState.value.copy(
            doubleExposurePreviewMode = _uiState.value.doubleExposurePreviewMode.next(),
        )
    }

    fun finalizeUnfinishedAsSingle() {
        val work = _uiState.value.activeAcrossTimeWork ?: return
        if (work.secondCapture != null) return
        viewModelScope.launch {
            container.acrossTimeCoordinator.finalizeAsSingle(work.workID, container.clock.now().toEpochMilli())
            container.preferences.setCaptureFormat(CaptureFormat.SINGLE)
            refresh()
        }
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
                val settingsPre = container.preferences.currentSettings()
                val preDayKey = container.dayKeys.key(container.clock.now())
                val preNow = container.clock.now()
                val preReveal = RevealScheduleCalculator.calculate(
                    capturedAt = preNow,
                    mode = settingsPre.developmentMode,
                    revealHour = settingsPre.revealHour,
                    revealMinute = settingsPre.revealMinute,
                )
                val hasPendingPersonalWork = container.acrossTimeCoordinator.activePendingWork(preDayKey, preNow.toEpochMilli()) != null
                val isTogetherCapture = !hasPendingPersonalWork && container.togetherCoordinator.uiState.value.isPaired
                if (isTogetherCapture && !container.togetherCoordinator.uiState.value.isCaptureFormatLocked) {
                    val lockedOk = runCatching {
                        container.togetherCoordinator.lockCaptureFormatForFirstShotIfNeeded()
                    }.isSuccess
                    if (!lockedOk) {
                        _uiState.value = _uiState.value.copy(
                            isCapturing = false,
                            statusMessage = "等待共同灵感与摄影形式同步，快门尚未使用。",
                        )
                        return@launch
                    }
                }
                val frozenTogetherSnapshot = if (isTogetherCapture) {
                    container.togetherCoordinator.makeCaptureContextSnapshot(
                        dayKey = preDayKey,
                        capturedAtEpochMillis = preNow.toEpochMilli(),
                        personalRevealAtEpochMillis = preReveal.revealAt.toEpochMilli(),
                    )
                } else {
                    null
                }
                if (isTogetherCapture && frozenTogetherSnapshot == null) {
                    _uiState.value = _uiState.value.copy(
                        isCapturing = false,
                        statusMessage = "请先确认今日共同灵感，快门尚未使用。",
                    )
                    return@launch
                }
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
                val filmPresetId = selectedFilm?.id ?: settings.defaultFilmPresetId
                val renderSeed = Random.nextLong(1L, Long.MAX_VALUE)
                val nextArchiveNo = (container.database.artworkDao().maxArchiveNumber() ?: 0) + 1
                val zoneId = ZoneId.systemDefault()
                val devSnapshot = if (TemperatureResponseProfile.isSupportedPolaroid(filmPresetId)) {
                    val tempReading = TemperatureProvider.resolveTemperature(
                        mode = settings.seasonalDevelopmentMode,
                        nowMillis = snapshot.consumedAt.toEpochMilli(),
                        zoneId = zoneId,
                        location = locationSnapshot,
                    )
                    TemperatureDevelopmentEngine.resolve(
                        filmStockId = filmPresetId,
                        mode = settings.seasonalDevelopmentMode,
                        temperatureCelsius = tempReading.celsius,
                        temperatureSource = tempReading.source,
                        capturedAtEpochMillis = snapshot.consumedAt.toEpochMilli(),
                        timezoneIdentifier = zoneId.id,
                        developmentSeed = renderSeed,
                    )
                } else null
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
                    developmentSnapshot = devSnapshot,
                )
                val momentJsonStr = json.encodeToString(moment)
                val pendingWork = current.activeAcrossTimeWork
                var finalOriginalName = saved.originalName
                var finalThumbName = saved.thumbnailName
                var effectiveRevealMillis = schedule.revealAt.toEpochMilli()
                var workIdToSave: String? = null
                var frameIndexToSave: Int? = null

                if (!isTogetherCapture && pendingWork != null && pendingWork.state == AcrossTimeWorkState.READY_FOR_SECOND && pendingWork.firstCapture != null) {
                    val firstCap = pendingWork.firstCapture
                    val secondCap = CaptureRecordSnapshot(
                        captureID = UUID.randomUUID().toString(),
                        workID = pendingWork.workID,
                        frameIndex = 2,
                        capturedAtEpochMillis = snapshot.consumedAt.toEpochMilli(),
                        effectiveDayID = snapshot.dayKey,
                        timeZoneIdentifier = zoneId.id,
                        sourceImageName = saved.originalName,
                        thumbnailName = saved.thumbnailName,
                        revealAtEpochMillis = schedule.revealAt.toEpochMilli(),
                        momentJson = momentJsonStr,
                        developmentSnapshot = devSnapshot,
                        filmProfileID = filmPresetId,
                        paperProfileID = selectedFilm?.paperTemplate?.id,
                        filmSeed = renderSeed,
                    )
                    var updatingWork = pendingWork.copy(
                        secondCapture = secondCap,
                        secondCaptureDate = snapshot.dayKey,
                        state = AcrossTimeWorkState.COMPOSITING,
                        updatedAtEpochMillis = snapshot.consumedAt.toEpochMilli(),
                    )
                    container.acrossTimeCoordinator.save(updatingWork)

                    val firstBytes = runCatching { container.photoStorage.readOriginal(firstCap.sourceImageName) }.getOrNull()
                    val composedBytes = if (firstBytes != null) {
                        if (pendingWork.format == CaptureFormat.HALF_FRAME) {
                            HalfFrameRenderer.renderJpeg(
                                firstBytes = firstBytes,
                                secondBytes = bytes,
                                profile = selectedFilm,
                                firstSeed = firstCap.filmSeed ?: 1L,
                                secondSeed = renderSeed,
                                firstSeasonalParams = firstCap.developmentSnapshot?.resolvedRenderParameters,
                                secondSeasonalParams = devSnapshot?.resolvedRenderParameters,
                                firstDateLabel = shortMonthDay(firstCap.capturedAtEpochMillis, zoneId),
                                secondDateLabel = shortMonthDay(snapshot.consumedAt.toEpochMilli(), zoneId),
                                isFullResolution = true,
                            )
                        } else {
                            DoubleExposureRenderer.renderJpeg(
                                firstBytes = firstBytes,
                                secondBytes = bytes,
                                profile = selectedFilm,
                                seed = renderSeed,
                                blendMode = pendingWork.blendMode,
                                seasonalParams = devSnapshot?.resolvedRenderParameters,
                                isFullResolution = true,
                            )
                        }
                    } else null

                    if (composedBytes != null) {
                        val savedFinal = container.photoStorage.save(composedBytes)
                        finalOriginalName = savedFinal.originalName
                        finalThumbName = savedFinal.thumbnailName
                        effectiveRevealMillis = maxOf(firstCap.revealAtEpochMillis, schedule.revealAt.toEpochMilli())
                        workIdToSave = pendingWork.workID
                        frameIndexToSave = 2
                        updatingWork = updatingWork.copy(
                            finalImageName = savedFinal.originalName,
                            finalThumbnailName = savedFinal.thumbnailName,
                            finalRevealAtEpochMillis = effectiveRevealMillis,
                            finalDevelopmentSnapshot = devSnapshot,
                            state = AcrossTimeWorkState.COMPLETED,
                            updatedAtEpochMillis = snapshot.consumedAt.toEpochMilli(),
                        )
                        container.acrossTimeCoordinator.save(updatingWork)
                        container.preferences.setCaptureFormat(CaptureFormat.SINGLE)
                    } else {
                        container.acrossTimeCoordinator.save(
                            updatingWork.copy(
                                state = AcrossTimeWorkState.RECOVERABLE_ERROR,
                                recoveryStage = "compositing",
                            ),
                        )
                    }
                } else if (!isTogetherCapture && current.captureFormat.isAcrossTime) {
                    val newWorkId = UUID.randomUUID().toString()
                    val firstCap = CaptureRecordSnapshot(
                        captureID = UUID.randomUUID().toString(),
                        workID = newWorkId,
                        frameIndex = 1,
                        capturedAtEpochMillis = snapshot.consumedAt.toEpochMilli(),
                        effectiveDayID = snapshot.dayKey,
                        timeZoneIdentifier = zoneId.id,
                        sourceImageName = saved.originalName,
                        thumbnailName = saved.thumbnailName,
                        revealAtEpochMillis = schedule.revealAt.toEpochMilli(),
                        momentJson = momentJsonStr,
                        developmentSnapshot = devSnapshot,
                        filmProfileID = filmPresetId,
                        paperProfileID = selectedFilm?.paperTemplate?.id,
                        filmSeed = renderSeed,
                    )
                    val newWork = AcrossTimeWork(
                        workID = newWorkId,
                        format = current.captureFormat,
                        state = AcrossTimeWorkState.WAITING_FOR_SECOND,
                        createdAtEpochMillis = snapshot.consumedAt.toEpochMilli(),
                        updatedAtEpochMillis = snapshot.consumedAt.toEpochMilli(),
                        firstCapture = firstCap,
                        firstCaptureDate = snapshot.dayKey,
                        earliestSecondCaptureDate = AcrossTimeCoordinator.nextDayKey(snapshot.dayKey),
                        intervalType = AcrossTimeIntervalType.NEXT_DAY,
                        pairedPromptSnapshot = current.pairedSelection?.selected,
                        inspirationModeRaw = settings.inspirationMode.rawValue,
                        filmProfileID = filmPresetId,
                        paperProfileID = selectedFilm?.paperTemplate?.id,
                        filmSeed = renderSeed,
                    )
                    container.acrossTimeCoordinator.save(newWork)
                    workIdToSave = newWorkId
                    frameIndexToSave = 1
                }

                val personalPrompt = current.dailyPrompt
                val finalSnapshot = frozenTogetherSnapshot ?: app.luminous.core.together.CaptureContextSnapshot(
                    schemaVersion = 1,
                    dayKey = snapshot.dayKey,
                    scope = "personal",
                    promptId = personalPrompt?.prompt?.id ?: "personal",
                    promptTitle = if (personalPrompt?.mode == app.luminous.models.InspirationMode.FREESTYLE) "无题" else (personalPrompt?.prompt?.title ?: "今日作品"),
                    englishTitle = personalPrompt?.prompt?.englishTitle,
                    promptType = personalPrompt?.prompt?.type?.toString()?.lowercase() ?: "poetry",
                    catalogVersion = "1",
                    visualSeed = 0L,
                    colorHexA = personalPrompt?.prompt?.visual?.colors?.firstOrNull(),
                    colorHexB = personalPrompt?.prompt?.visual?.colors?.getOrNull(1),
                    captureFormat = current.captureFormat.name.lowercase(),
                    captureSchedule = if (current.captureFormat.isAcrossTime) "acrossDays" else "sameDay",
                    inspirationMode = settings.inspirationMode.rawValue,
                    frameIndex = frameIndexToSave,
                    exposureIndex = frameIndexToSave,
                    capturedAtEpochMillis = snapshot.consumedAt.toEpochMilli(),
                    personalRevealAtEpochMillis = effectiveRevealMillis,
                )
                val hasNativePaper = selectedFilm?.paperTemplate != null
                val autoPaperActive = !hasNativePaper && settings.autoPaperEnabled
                val resolvedPaperMode = when {
                    hasNativePaper -> app.luminous.core.imaging.PaperMode.BUILT_IN.wireValue
                    autoPaperActive -> app.luminous.core.imaging.PaperMode.AUTO.wireValue
                    else -> app.luminous.core.imaging.PaperMode.NONE.wireValue
                }
                val resolvedAutoPaperTemplateId = if (autoPaperActive) settings.autoPaperTemplateId else null
                val captureAdjustments = if (autoPaperActive) {
                    app.luminous.core.imaging.ImageAdjustments(
                        paperMode = resolvedPaperMode,
                        autoPaperEnabled = true,
                        autoPaperTemplateId = resolvedAutoPaperTemplateId,
                    )
                } else {
                    null
                }
                val artwork = ArtworkEntity(
                    dayKey = snapshot.dayKey,
                    originalName = finalOriginalName,
                    thumbnailName = finalThumbName,
                    capturedAtEpochMillis = snapshot.consumedAt.toEpochMilli(),
                    revealAtEpochMillis = effectiveRevealMillis,
                    filmPresetId = filmPresetId,
                    paperTemplateId = selectedFilm?.paperTemplate?.id ?: resolvedAutoPaperTemplateId ?: "classic",
                    renderSeed = renderSeed,
                    archiveNumber = nextArchiveNo,
                    adjustmentsJson = captureAdjustments?.let { json.encodeToString(it) },
                    momentJson = momentJsonStr,
                    workId = workIdToSave,
                    frameIndex = frameIndexToSave,
                    captureContextJson = json.encodeToString(finalSnapshot),
                )
                container.database.artworkDao().insert(artwork)
                val backgroundTogetherSync = frozenTogetherSnapshot != null &&
                    frozenTogetherSnapshot.sessionId != null &&
                    frozenTogetherSnapshot.pairingId != null
                if (backgroundTogetherSync) {
                    val delaySeconds = ((effectiveRevealMillis - snapshot.consumedAt.toEpochMilli()) / 1000L)
                        .coerceAtLeast(0L)
                        .toInt()
                    val renderMeta = app.luminous.core.together.TogetherPhotoRenderMeta(
                        filmPresetId = filmPresetId,
                        renderSeed = renderSeed,
                        seasonalParams = devSnapshot?.resolvedRenderParameters,
                        paperMode = resolvedPaperMode,
                        autoPaperEnabled = autoPaperActive,
                        autoPaperTemplateId = resolvedAutoPaperTemplateId,
                    ).encodeCompactJson()
                    container.togetherCoordinator.stageLocalTogetherCapture(
                        sessionId = frozenTogetherSnapshot!!.sessionId!!,
                        pairingId = frozenTogetherSnapshot.pairingId!!,
                        assignmentIndex = frozenTogetherSnapshot.assignmentIndex,
                        captureFormat = frozenTogetherSnapshot.captureFormat,
                        localCaptureId = snapshot.dayKey,
                        originalImageName = finalOriginalName,
                        revealDelaySeconds = delaySeconds,
                        renderMeta = renderMeta,
                    )
                }
                val isPendingReveal = container.clock.now().toEpochMilli() < effectiveRevealMillis
                container.shutterGate.markSaved(snapshot.dayKey, pendingReveal = isPendingReveal)

                if (isPendingReveal) {
                    container.revealScheduler.schedule(
                        dayKey = snapshot.dayKey,
                        revealAt = Instant.ofEpochMilli(effectiveRevealMillis),
                        now = container.clock.now(),
                    )
                }

                _uiState.value = _uiState.value.copy(
                    isCapturing = false,
                    todayShutterState = if (isPendingReveal) ShutterState.PENDING_REVEAL else ShutterState.REVEALED,
                    captureCompleted = true,
                )
                if (backgroundTogetherSync) {
                    container.togetherCoordinator.kickoffBackgroundTogetherSync(container.photoStorage)
                }
                kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.NonCancellable + kotlinx.coroutines.Dispatchers.Default).launch {
                    container.chromaCoordinator.analyzeArtworkIfNeeded(snapshot.dayKey)
                }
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

    private fun shortMonthDay(epochMillis: Long, zoneId: ZoneId): String {
        val formatter = java.time.format.DateTimeFormatter.ofPattern("MMM dd", java.util.Locale.ENGLISH)
        return java.time.Instant.ofEpochMilli(epochMillis).atZone(zoneId).format(formatter).uppercase()
    }

    class Factory(private val container: LuminousAppContainer) : ViewModelProvider.Factory {
        @Suppress("UNCHECKED_CAST")
        override fun <T : ViewModel> create(modelClass: Class<T>): T = CameraViewModel(container) as T
    }
}
