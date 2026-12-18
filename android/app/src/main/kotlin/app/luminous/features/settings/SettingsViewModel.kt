package app.luminous.features.settings

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import app.luminous.app.LuminousAppContainer
import app.luminous.core.seasonal.SeasonalDevelopmentMode
import app.luminous.core.storage.DevelopmentMode
import app.luminous.core.storage.UserSettings
import app.luminous.designsystem.LuminousAppearance
import app.luminous.models.FilmProfile
import app.luminous.models.InspirationMode
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch

data class SettingsUiState(
    val settings: UserSettings = UserSettings(),
    val todayMode: InspirationMode = InspirationMode.CHOICE,
    val filmPresets: List<FilmProfile> = emptyList(),
    val storageUsageText: String = "正在计算…",
    val exportCacheBytes: Long = 0L,
    val cacheStatusMessage: String? = null,
    val locationClearMessage: String? = null,
    val cameraPermissionStatus: String = "检查中…",
    val notificationPermissionStatus: String = "检查中…",
    val locationPermissionStatus: String = "检查中…",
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
                .getOrDefault(InspirationMode.CHOICE)
            _uiState.value = _uiState.value.copy(todayMode = todayMode)
            refreshStorage()

            container.preferences.settingsFlow.collectLatest { settings ->
                _uiState.value = _uiState.value.copy(settings = settings)
            }
        }
    }

    fun selectAppearance(appearance: LuminousAppearance) {
        viewModelScope.launch {
            container.preferences.setAppearance(appearance)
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

    fun selectSeasonalDevelopmentMode(mode: SeasonalDevelopmentMode) {
        viewModelScope.launch {
            container.preferences.setSeasonalDevelopmentMode(mode)
        }
    }

    fun setRevealTime(hour: Int, minute: Int) {
        viewModelScope.launch {
            container.preferences.setRevealTime(hour, minute)
        }
    }

    fun selectDefaultFilmPreset(presetId: String) {
        viewModelScope.launch {
            container.preferences.setDefaultFilmPresetId(presetId)
        }
    }

    fun setAutoPaperEnabled(enabled: Boolean) {
        viewModelScope.launch {
            container.preferences.setAutoPaperEnabled(enabled)
        }
    }

    fun setAutoPaperTemplateId(templateId: String) {
        viewModelScope.launch {
            container.preferences.setAutoPaperTemplateId(templateId)
        }
    }

    fun setRecordLocation(enabled: Boolean) {
        viewModelScope.launch { container.preferences.setRecordLocation(enabled) }
    }

    fun setRecordWeather(enabled: Boolean) {
        viewModelScope.launch { container.preferences.setRecordWeather(enabled) }
    }

    fun setShutterWarning(enabled: Boolean) {
        viewModelScope.launch { container.preferences.setShutterWarning(enabled) }
    }

    fun setSaveToLibrary(enabled: Boolean) {
        viewModelScope.launch { container.preferences.setSaveToLibrary(enabled) }
    }

    fun setRecordLight(enabled: Boolean) {
        viewModelScope.launch { container.preferences.setRecordLight(enabled) }
    }

    fun setRecordLunar(enabled: Boolean) {
        viewModelScope.launch { container.preferences.setRecordLunar(enabled) }
    }

    fun refreshPermissions(context: android.content.Context) {
        val cameraGranted = androidx.core.content.ContextCompat.checkSelfPermission(
            context,
            android.Manifest.permission.CAMERA,
        ) == android.content.pm.PackageManager.PERMISSION_GRANTED
        val locationGranted = app.luminous.core.sensors.MomentLocationProvider.hasLocationPermission(context)
        val notifGranted = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.TIRAMISU) {
            androidx.core.content.ContextCompat.checkSelfPermission(
                context,
                android.Manifest.permission.POST_NOTIFICATIONS,
            ) == android.content.pm.PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
        _uiState.value = _uiState.value.copy(
            cameraPermissionStatus = if (cameraGranted) "已允许" else "未开启",
            notificationPermissionStatus = if (notifGranted) "已允许" else "未开启",
            locationPermissionStatus = if (locationGranted) "使用期间已允许" else "未开启",
        )
    }

    fun clearHistoricalLocationData() {
        viewModelScope.launch {
            _uiState.value = _uiState.value.copy(
                locationClearMessage = "历史作品未保存精确位置或已清除。",
            )
        }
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
