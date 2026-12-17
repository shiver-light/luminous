package app.luminous.features.journal

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import app.luminous.app.LuminousAppContainer
import app.luminous.core.acrosstime.AcrossTimeWork
import app.luminous.core.acrosstime.AcrossTimeWorkState
import app.luminous.core.acrosstime.CaptureFormat
import app.luminous.core.chroma.ChromaAnalyzer
import app.luminous.core.chroma.ChromaSignature
import app.luminous.core.imaging.FilmEngine
import app.luminous.core.imaging.FilmRenderQuality
import app.luminous.core.imaging.ImageAdjustments
import app.luminous.core.shutter.ShutterState
import app.luminous.core.storage.SavedPhotoFiles
import app.luminous.core.storage.db.ArtworkEntity
import app.luminous.models.MomentMetadata
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.serialization.json.Json

enum class JournalDayStatus {
    EMPTY,
    REVEALED,
    PENDING_REVEAL,
    CONSUMED_NO_PHOTO,
}

data class JournalDayCell(
    val dayNumber: Int?,
    val dayKey: String?,
    val status: JournalDayStatus = JournalDayStatus.EMPTY,
    val isToday: Boolean = false,
    val isFuture: Boolean = false,
    val artwork: ArtworkEntity? = null,
    val thumbnailBitmap: Bitmap? = null,
    val isUnfinishedAcrossTime: Boolean = false,
    val chroma: ChromaSignature? = null,
)

data class JournalUiState(
    val year: Int = 2026,
    val month: Int = 1,
    val currentYear: Int = 2026,
    val currentMonth: Int = 1,
    val isCurrentMonth: Boolean = true,
    val canAdvance: Boolean = false,
    val cells: List<JournalDayCell> = emptyList(),
    val revealedCountInMonth: Int = 0,
    val isChromaMode: Boolean = false,
    val isYearChromaMode: Boolean = false,
    val monthlyChroma: ChromaSignature? = null,
    val monthlyColorDaysCount: Int = 0,
    val yearChromaEntries: Map<String, ChromaSignature> = emptyMap(),
    val yearlyChroma: ChromaSignature? = null,
    val yearlyColorDaysCount: Int = 0,
    val showEasterEgg: Boolean = false,
    val exceptionPresentation: ExceptionPresentation? = null,
    val shakeTapDayKey: String? = null,
    val shakeTapFeedback: TimeExceptionFeedback? = null,
    val shakeTriggerToken: Int = 0,
    val easterEggErrorMessage: String? = null,
    val todayDayKey: String = "",
    val activeEggId: String? = null,
    val activeResolvedEntry: TimeExceptionResolvedEntry? = null,
)

class JournalViewModel(private val container: LuminousAppContainer) : ViewModel() {
    private val json = Json { ignoreUnknownKeys = true }
    private val navigation = CalendarMonthNavigation(clock = container.clock)
    private val tapTracker = TimeExceptionTapTracker()
    private val _uiState = MutableStateFlow(JournalUiState())
    val uiState: StateFlow<JournalUiState> = _uiState.asStateFlow()

    init {
        refresh()
    }

    fun refresh() {
        viewModelScope.launch {
            navigation.syncWithClock()
            loadMonth()
        }
    }

    fun shiftMonth(delta: Long) {
        viewModelScope.launch {
            if (navigation.shift(delta)) {
                loadMonth()
            }
        }
    }

    fun returnToCurrentMonth() {
        viewModelScope.launch {
            navigation.returnToCurrentMonth()
            tapTracker.reset()
            loadMonth()
        }
    }

    fun selectYearMonth(year: Int, month: Int) {
        viewModelScope.launch {
            if (navigation.selectMonth(year, month)) {
                tapTracker.reset()
                loadMonth()
            }
        }
    }

    fun toggleChromaMode() {
        viewModelScope.launch {
            val next = !_uiState.value.isChromaMode
            container.preferences.setTimelineChromaView(next)
            _uiState.value = _uiState.value.copy(
                isChromaMode = next,
                isYearChromaMode = if (!next) false else _uiState.value.isYearChromaMode,
            )
        }
    }

    fun setYearChromaMode(enabled: Boolean) {
        viewModelScope.launch {
            _uiState.value = _uiState.value.copy(isYearChromaMode = enabled)
            if (enabled) {
                loadYearChroma(_uiState.value.year)
            }
        }
    }

    private suspend fun loadYearChroma(year: Int) {
        val prefix = String.format("%04d-", year)
        val todayKey = container.dayKeys.key(container.clock.now())
        val nowMillis = container.clock.now().toEpochMilli()
        val allArtworks = container.database.artworkDao().getAllActive()
        val allWorks = container.acrossTimeCoordinator.allWorks()
        val worksById = allWorks.associateBy { it.workID }
        val mapped = buildMap {
            for (art in allArtworks) {
                if (!art.dayKey.startsWith(prefix) || art.dayKey > todayKey) continue
                val linkedWork = art.workId?.let { worksById[it] }
                val effectiveReveal = linkedWork?.finalRevealAtEpochMillis ?: art.revealAtEpochMillis
                if (nowMillis < effectiveReveal) continue
                val sig = if (linkedWork?.format == CaptureFormat.HALF_FRAME && linkedWork.state == AcrossTimeWorkState.COMPLETED) {
                    if (art.dayKey == linkedWork.firstCaptureDate) {
                        linkedWork.firstCapture?.chromaSignature ?: container.chromaCoordinator.decode(art.chromaJson)
                    } else {
                        linkedWork.secondCapture?.chromaSignature ?: container.chromaCoordinator.decode(art.chromaJson)
                    }
                } else {
                    container.chromaCoordinator.decode(art.chromaJson)
                }
                if (sig != null && sig.analysisStatus == app.luminous.core.chroma.ChromaAnalysisStatus.COMPLETED) {
                    put(art.dayKey, sig)
                }
            }
        }
        val agg = ChromaAnalyzer.aggregate(
            signatures = mapped.values.toList(),
            palette = container.chromaCoordinator.palette,
            config = container.chromaCoordinator.config,
            nowMillis = nowMillis,
        )
        _uiState.value = _uiState.value.copy(
            yearChromaEntries = mapped,
            yearlyColorDaysCount = mapped.size,
            yearlyChroma = agg,
        )
    }

    private fun currentTimeExceptionUserId(): String =
        container.timeExceptionUsageStore.resolvedUserId(
            container.togetherCoordinator.uiState.value.currentUserId,
        )

    fun registerDayTap(dayKey: String): TimeExceptionTapResult {
        val todayKey = container.dayKeys.key(container.clock.now())
        val userId = currentTimeExceptionUserId()
        val tsState = container.togetherCoordinator.uiState.value
        val entry = container.timeExceptionDateResolver.resolveEntry(
            calendarDayKey = dayKey,
            todayKey = todayKey,
            userId = userId,
            userProfile = tsState.userProfile,
            partnerProfile = tsState.partnerProfile,
            pairingId = tsState.pairingStatus?.pairingId,
            isPaired = tsState.isPaired,
        )
        if (entry == null || !container.timeExceptionUsageStore.canUse(entry, todayKey, userId)) {
            tapTracker.reset()
            _uiState.value = _uiState.value.copy(
                shakeTapDayKey = null,
                shakeTapFeedback = null,
            )
            return TimeExceptionTapResult(tapCount = 0, triggered = false)
        }
        val result = tapTracker.registerTap(dayKey, isTriggerable = true)
        if (result.triggered) {
            val presentation = container.timeExceptionTextResolver.resolvePresentation(
                entry = entry,
                fallbackStore = container.timeExceptionContentStore,
            )
            _uiState.value = _uiState.value.copy(
                showEasterEgg = true,
                exceptionPresentation = presentation,
                shakeTapDayKey = null,
                shakeTapFeedback = null,
                todayDayKey = todayKey,
                activeEggId = entry.primaryEggId,
                activeResolvedEntry = entry,
            )
        } else {
            val feedback = TimeExceptionFeedback.forTap(result.tapCount)
            _uiState.value = _uiState.value.copy(
                shakeTapDayKey = if (feedback != null) dayKey else null,
                shakeTapFeedback = feedback,
                shakeTriggerToken = _uiState.value.shakeTriggerToken + 1,
            )
        }
        return result
    }

    fun dismissEasterEgg() {
        _uiState.value = _uiState.value.copy(
            showEasterEgg = false,
            exceptionPresentation = null,
            activeEggId = null,
            activeResolvedEntry = null,
        )
    }

    fun reexposeToday() {
        viewModelScope.launch {
            val todayKey = container.dayKeys.key(container.clock.now())
            val entry = _uiState.value.activeResolvedEntry
            val eggId = entry?.primaryEggId ?: _uiState.value.activeEggId ?: TimeExceptionSpecialDate.ALL.first().id
            val userId = currentTimeExceptionUserId()
            val opId = java.util.UUID.randomUUID().toString().lowercase()
            if (!container.timeExceptionUsageStore.beginUsage(
                    eggId = eggId,
                    dayKey = todayKey,
                    userId = userId,
                    operationId = opId,
                    action = TimeExceptionAction.RESET_SHUTTER,
                    eggIds = entry?.eggIds.orEmpty(),
                    dateKey = entry?.dateKey,
                )
            ) {
                dismissEasterEgg()
                return@launch
            }
            val togetherResetResult = runCatching {
                container.togetherCoordinator.resetMyTogetherShutter(todayKey)
            }
            if (togetherResetResult.isFailure && container.togetherCoordinator.uiState.value.isPaired) {
                container.timeExceptionUsageStore.cancelUsage(opId)
                val err = togetherResetResult.exceptionOrNull()
                android.util.Log.e("JournalViewModel", "resetMyTogetherShutter failed", err)
                _uiState.value = _uiState.value.copy(
                    showEasterEgg = false,
                    exceptionPresentation = null,
                    activeEggId = null,
                    easterEggErrorMessage = "双人快门撤回失败，请检查网络后重试。",
                )
                return@launch
            }
            val artwork = container.database.artworkDao().getByDayKey(todayKey)
            if (artwork != null) {
                runCatching {
                    container.photoStorage.delete(
                        SavedPhotoFiles(artwork.originalName, artwork.thumbnailName),
                    )
                }
            }
            container.database.artworkDao().deleteByDayKey(todayKey)
            container.database.shutterDao().deleteByDayKey(todayKey)
            container.chromaCoordinator.invalidate(todayKey)
            container.acrossTimeCoordinator.handleDayReset(todayKey, container.clock.now().toEpochMilli())
            container.timeExceptionUsageStore.commitUsage(opId)
            _uiState.value = _uiState.value.copy(
                showEasterEgg = false,
                exceptionPresentation = null,
                activeEggId = null,
            )
            loadMonth()
        }
    }

    fun resetTodayTheme(onResetComplete: () -> Unit = {}) {
        viewModelScope.launch {
            val nowMillis = container.clock.now().toEpochMilli()
            val todayKey = container.dayKeys.key(container.clock.now())
            val entry = _uiState.value.activeResolvedEntry
            val eggId = entry?.primaryEggId ?: _uiState.value.activeEggId ?: TimeExceptionSpecialDate.ALL.first().id
            val userId = currentTimeExceptionUserId()
            val opId = java.util.UUID.randomUUID().toString().lowercase()
            if (!container.timeExceptionUsageStore.beginUsage(
                    eggId = eggId,
                    dayKey = todayKey,
                    userId = userId,
                    operationId = opId,
                    action = TimeExceptionAction.RESELECT_INSPIRATION,
                    eggIds = entry?.eggIds.orEmpty(),
                    dateKey = entry?.dateKey,
                )
            ) {
                dismissEasterEgg()
                return@launch
            }
            val shutterUsed = runCatching { container.shutterGate.record(todayKey) != null }.getOrDefault(false)
            runCatching {
                val pendingWork = container.acrossTimeCoordinator.activePendingWork(todayKey, nowMillis)
                if (pendingWork != null) {
                    throw IllegalStateException("已拍下第一张跨日作品，请先保留为单幅或重置后再重选主题。")
                }
                if (container.togetherCoordinator.uiState.value.isPaired) {
                    container.togetherCoordinator.resetTogetherPrompt(todayKey)
                }
                val regenerated = container.promptService.regenerateToday(isShutterConsumed = shutterUsed)
                container.pairedPromptRepository.clearAllSelectionsForDay(todayKey)
                val format = container.preferences.settingsFlow.first().captureFormat
                if (format.isAcrossTime) {
                    container.pairedPromptRepository.rerollForDebug(todayKey, format, regenerated.mode)
                }
            }.onSuccess {
                container.timeExceptionUsageStore.commitUsage(opId)
                _uiState.value = _uiState.value.copy(
                    showEasterEgg = false,
                    exceptionPresentation = null,
                    activeEggId = null,
                    easterEggErrorMessage = null,
                )
                onResetComplete()
            }.onFailure { err ->
                container.timeExceptionUsageStore.cancelUsage(opId)
                _uiState.value = _uiState.value.copy(
                    showEasterEgg = false,
                    exceptionPresentation = null,
                    activeEggId = null,
                    easterEggErrorMessage = err.message ?: "无法重置今日主题。",
                )
            }
        }
    }

    fun clearEasterEggError() {
        _uiState.value = _uiState.value.copy(easterEggErrorMessage = null)
    }

    private suspend fun loadMonth() {
        val selected = navigation.selected
        val current = navigation.currentMonth()
        val todayKey = container.dayKeys.key(container.clock.now())
        val daysInMonth = selected.daysInMonth()
        val startKey = selected.dayKey(1)
        val endKey = selected.dayKey(daysInMonth)

        val artworks = container.database.artworkDao()
            .getActiveInRange(startKey, endKey)
            .associateBy { it.dayKey }
        val shutters = container.shutterGate.allRecords()
            .filter { it.dayKey in startKey..endKey }
            .associateBy { it.dayKey }
        val allWorks = container.acrossTimeCoordinator.allWorks()
        val worksById = allWorks.associateBy { it.workID }
        val worksByDay = buildMap<String, AcrossTimeWork> {
            allWorks.forEach { w ->
                put(w.firstCaptureDate, w)
                w.secondCaptureDate?.let { put(it, w) }
            }
        }
        val nowMillis = container.clock.now().toEpochMilli()

        val leadingEmpty = selected.firstDayLeadingEmptyCells()
        val cells = buildList {
            repeat(leadingEmpty) {
                add(JournalDayCell(dayNumber = null, dayKey = null))
            }
            for (day in 1..daysInMonth) {
                val key = selected.dayKey(day)
                val artwork = artworks[key]
                val shutter = shutters[key]
                val linkedWork = artwork?.workId?.let { worksById[it] } ?: worksByDay[key]
                val isUnfinished = linkedWork?.state?.isPendingContinuation == true
                val effectiveRevealAt = linkedWork?.finalRevealAtEpochMillis ?: artwork?.revealAtEpochMillis
                val isPending = effectiveRevealAt != null && nowMillis < effectiveRevealAt
                val status = when {
                    shutter?.state == ShutterState.PENDING_REVEAL || isPending -> JournalDayStatus.PENDING_REVEAL
                    artwork != null && shutter?.state != ShutterState.DELETED -> JournalDayStatus.REVEALED
                    shutter != null -> JournalDayStatus.CONSUMED_NO_PHOTO
                    else -> JournalDayStatus.EMPTY
                }
                val thumbBitmap = if (status == JournalDayStatus.REVEALED && artwork != null) {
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
                        val momentMeta = artwork.momentJson?.let {
                            runCatching { json.decodeFromString<MomentMetadata>(it) }.getOrNull()
                        }
                        if (bytes != null && profile != null) {
                            FilmEngine.renderBitmap(
                                imageBytes = bytes,
                                profile = profile,
                                seed = artwork.renderSeed,
                                adjustments = adj,
                                quality = FilmRenderQuality.Preview(maxDimension = 220, includePaper = true),
                                seasonalParams = momentMeta?.developmentSnapshot?.resolvedRenderParameters,
                            )
                        } else {
                            null
                        }
                    }
                } else {
                    null
                }
                val dayChroma = if (status == JournalDayStatus.REVEALED && artwork != null) {
                    if (linkedWork?.format == CaptureFormat.HALF_FRAME && linkedWork.state == AcrossTimeWorkState.COMPLETED) {
                        if (key == linkedWork.firstCaptureDate) {
                            linkedWork.firstCapture?.chromaSignature ?: container.chromaCoordinator.decode(artwork.chromaJson)
                        } else {
                            linkedWork.secondCapture?.chromaSignature ?: container.chromaCoordinator.decode(artwork.chromaJson)
                        }
                    } else {
                        container.chromaCoordinator.decode(artwork.chromaJson)
                    }
                } else {
                    null
                }
                add(
                    JournalDayCell(
                        dayNumber = day,
                        dayKey = key,
                        status = status,
                        isToday = key == todayKey,
                        isFuture = key > todayKey,
                        artwork = artwork,
                        thumbnailBitmap = thumbBitmap,
                        isUnfinishedAcrossTime = isUnfinished,
                        chroma = dayChroma,
                    ),
                )
            }
        }

        val savedChromaPref = container.preferences.settingsFlow.first().timelineChromaView
        val monthSigs = cells.filter { it.status == JournalDayStatus.REVEALED }.mapNotNull { it.chroma }
        val monthlyAgg = ChromaAnalyzer.aggregate(
            signatures = monthSigs,
            palette = container.chromaCoordinator.palette,
            config = container.chromaCoordinator.config,
            nowMillis = nowMillis,
        )

        _uiState.value = _uiState.value.copy(
            year = selected.year,
            month = selected.month,
            currentYear = current.year,
            currentMonth = current.month,
            isCurrentMonth = navigation.isCurrentMonth,
            canAdvance = navigation.canAdvance,
            cells = cells,
            revealedCountInMonth = cells.count { it.status == JournalDayStatus.REVEALED },
            isChromaMode = savedChromaPref,
            monthlyChroma = monthlyAgg,
            monthlyColorDaysCount = monthSigs.size,
        )

        val missingKeys = cells
            .filter { it.status == JournalDayStatus.REVEALED && it.chroma == null && it.dayKey != null }
            .mapNotNull { it.dayKey }
        if (missingKeys.isNotEmpty()) {
            container.chromaCoordinator.scheduleBackfill(missingKeys)
        }
        if (_uiState.value.isYearChromaMode) {
            loadYearChroma(selected.year)
        }
    }

    class Factory(private val container: LuminousAppContainer) : ViewModelProvider.Factory {
        @Suppress("UNCHECKED_CAST")
        override fun <T : ViewModel> create(modelClass: Class<T>): T = JournalViewModel(container) as T
    }
}
