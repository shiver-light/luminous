package app.luminous.features.settings

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import app.luminous.app.LuminousAppContainer
import app.luminous.core.storage.DevelopmentMode
import app.luminous.core.storage.UserSettings
import app.luminous.models.FilmProfile
import app.luminous.models.InspirationMode
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch

data class SettingsUiState(
    val settings: UserSettings = UserSettings(),
    val todayMode: InspirationMode = InspirationMode.SERENDIPITY,
    val filmPresets: List<FilmProfile> = emptyList(),
    val storageUsageText: String = "正在计算…",
    val exportCacheBytes: Long = 0L,
    val cacheStatusMessage: String? = null,
)

class SettingsViewModel(private val container: LuminousAppContainer) : ViewModel() {
    private val _uiState = MutableStateFlow(
        SettingsUiState(
            filmPresets = container.catalogSnapshot?.filmPresets ?: emptyList(),
        ),
    )
    val uiState: StateFlow<SettingsUiState> = _uiState.asStateFlow()

    init {
        viewModelScope.launch {
            val todayMode = runCatching { container.promptService.today().mode }
                .getOrDefault(InspirationMode.SERENDIPITY)
            _uiState.value = _uiState.value.copy(todayMode = todayMode)
            refreshStorage()

            container.preferences.settingsFlow.collectLatest { settings ->
                _uiState.value = _uiState.value.copy(settings = settings)
            }
        }
    }

    fun selectInspirationMode(mode: InspirationMode) {
        viewModelScope.launch {
            container.preferences.setInspirationMode(mode)
        }
    }

    fun selectDevelopmentMode(mode: DevelopmentMode) {
        viewModelScope.launch {
            container.preferences.setDevelopmentMode(mode)
        }
    }

    fun adjustRevealHour(delta: Int) {
        viewModelScope.launch {
            val current = _uiState.value.settings
            val nextHour = (current.revealHour + delta).mod(24)
            container.preferences.setRevealTime(nextHour, current.revealMinute)
        }
    }

    fun selectDefaultFilmPreset(presetId: String) {
        viewModelScope.launch {
            container.preferences.setDefaultFilmPresetId(presetId)
        }
    }

    fun setRecordLocation(enabled: Boolean) {
        viewModelScope.launch { container.preferences.setRecordLocation(enabled) }
    }

    fun setRecordWeather(enabled: Boolean) {
        viewModelScope.launch { container.preferences.setRecordWeather(enabled) }
    }

    fun setRecordOrientation(enabled: Boolean) {
        viewModelScope.launch { container.preferences.setRecordOrientation(enabled) }
    }

    fun refreshStorage() {
        viewModelScope.launch {
            val total = runCatching { container.photoStorage.usageBytes() }.getOrDefault(0L)
            val cache = runCatching { container.photoStorage.exportCacheBytes() }.getOrDefault(0L)
            val label = if (total < 1024L * 1024L) {
                "${total / 1024L} KB"
            } else {
                String.format("%.1f MB", total / (1024.0 * 1024.0))
            }
            _uiState.value = _uiState.value.copy(
                storageUsageText = label,
                exportCacheBytes = cache,
            )
        }
    }

    fun clearExportCache() {
        viewModelScope.launch {
            val currentCache = runCatching { container.photoStorage.exportCacheBytes() }.getOrDefault(0L)
            if (currentCache == 0L) {
                _uiState.value = _uiState.value.copy(cacheStatusMessage = "当前没有可清理的导出缓存。")
                return@launch
            }
            container.photoStorage.clearExportCache()
            refreshStorage()
            _uiState.value = _uiState.value.copy(cacheStatusMessage = "已清理临时导出缓存。")
        }
    }

    class Factory(private val container: LuminousAppContainer) : ViewModelProvider.Factory {
        @Suppress("UNCHECKED_CAST")
        override fun <T : ViewModel> create(modelClass: Class<T>): T = SettingsViewModel(container) as T
    }
}
