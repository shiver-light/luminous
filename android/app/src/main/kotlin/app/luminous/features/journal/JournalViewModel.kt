package app.luminous.features.journal

import android.graphics.Bitmap
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import app.luminous.app.LuminousAppContainer
import app.luminous.core.imaging.FilmEngine
import app.luminous.core.imaging.FilmRenderQuality
import app.luminous.core.imaging.ImageAdjustments
import app.luminous.core.shutter.ShutterState
import app.luminous.core.storage.SavedPhotoFiles
import app.luminous.core.storage.db.ArtworkEntity
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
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
    val showEasterEgg: Boolean = false,
    val exceptionPresentation: ExceptionPresentation? = null,
    val shakeTapDayKey: String? = null,
    val shakeTapFeedback: TimeExceptionFeedback? = null,
    val shakeTriggerToken: Int = 0,
    val easterEggErrorMessage: String? = null,
    val todayDayKey: String = "",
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

    fun registerDayTap(dayKey: String): TimeExceptionTapResult {
        val result = tapTracker.registerTap(dayKey)
        if (result.triggered) {
            val todayKey = container.dayKeys.key(container.clock.now())
            val presentation = container.timeExceptionContentStore.drawNext()
            _uiState.value = _uiState.value.copy(
                showEasterEgg = true,
                exceptionPresentation = presentation,
                shakeTapDayKey = null,
                shakeTapFeedback = null,
                todayDayKey = todayKey,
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
        )
    }

    fun reexposeToday() {
        viewModelScope.launch {
            val todayKey = container.dayKeys.key(container.clock.now())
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
            _uiState.value = _uiState.value.copy(showEasterEgg = false, exceptionPresentation = null)
            loadMonth()
        }
    }

    fun resetTodayTheme(onResetComplete: () -> Unit = {}) {
        viewModelScope.launch {
            val todayKey = container.dayKeys.key(container.clock.now())
            val shutterUsed = runCatching { container.shutterGate.record(todayKey) != null }.getOrDefault(false)
            runCatching {
                container.promptService.regenerateToday(isShutterConsumed = shutterUsed)
            }.onSuccess {
                _uiState.value = _uiState.value.copy(
                    showEasterEgg = false,
                    exceptionPresentation = null,
                    easterEggErrorMessage = null,
                )
                onResetComplete()
            }.onFailure { err ->
                _uiState.value = _uiState.value.copy(
                    showEasterEgg = false,
                    exceptionPresentation = null,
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

        val leadingEmpty = selected.firstDayLeadingEmptyCells()
        val cells = buildList {
            repeat(leadingEmpty) {
                add(JournalDayCell(dayNumber = null, dayKey = null))
            }
            for (day in 1..daysInMonth) {
                val key = selected.dayKey(day)
                val artwork = artworks[key]
                val shutter = shutters[key]
                val status = when {
                    shutter?.state == ShutterState.PENDING_REVEAL -> JournalDayStatus.PENDING_REVEAL
                    artwork != null && shutter?.state != ShutterState.DELETED -> JournalDayStatus.REVEALED
                    shutter != null -> JournalDayStatus.CONSUMED_NO_PHOTO
                    else -> JournalDayStatus.EMPTY
                }
                val thumbBitmap = if (status == JournalDayStatus.REVEALED && artwork != null) {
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
                            quality = FilmRenderQuality.Preview(maxDimension = 220, includePaper = true),
                        )
                    } else {
                        null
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
                    ),
                )
            }
        }

        _uiState.value = _uiState.value.copy(
            year = selected.year,
            month = selected.month,
            currentYear = current.year,
            currentMonth = current.month,
            isCurrentMonth = navigation.isCurrentMonth,
            canAdvance = navigation.canAdvance,
            cells = cells,
            revealedCountInMonth = cells.count { it.status == JournalDayStatus.REVEALED },
        )
    }

    class Factory(private val container: LuminousAppContainer) : ViewModelProvider.Factory {
        @Suppress("UNCHECKED_CAST")
        override fun <T : ViewModel> create(modelClass: Class<T>): T = JournalViewModel(container) as T
    }
}
