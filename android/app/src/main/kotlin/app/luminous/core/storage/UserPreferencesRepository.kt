package app.luminous.core.storage

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import app.luminous.core.acrosstime.CaptureFormat
import app.luminous.core.seasonal.SeasonalDevelopmentMode
import app.luminous.designsystem.LuminousAppearance
import app.luminous.models.InspirationMode
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map

private val Context.luminousDataStore: DataStore<Preferences> by preferencesDataStore(name = "luminous_settings")

enum class DevelopmentMode(val rawValue: String, val title: String, val summary: String) {
    INSTANT("instant", "立即显影", "拍摄后立即呈现作品"),
    DELAYED("delayed", "延迟显影", "留待今日稍晚时间再揭晓");

    companion object {
        fun fromRaw(value: String?): DevelopmentMode =
            entries.firstOrNull { it.rawValue == value } ?: DELAYED
    }
}

data class UserSettings(
    val appearance: LuminousAppearance = LuminousAppearance.EDITORIAL,
    val inspirationMode: InspirationMode = InspirationMode.CHOICE,
    val developmentMode: DevelopmentMode = DevelopmentMode.DELAYED,
    val seasonalDevelopmentMode: SeasonalDevelopmentMode = SeasonalDevelopmentMode.NATURAL,
    val captureFormat: CaptureFormat = CaptureFormat.SINGLE,
    val revealHour: Int = 20,
    val revealMinute: Int = 0,
    val defaultFilmPresetId: String = "polaroid_sx70",
    val shutterWarning: Boolean = false,
    val saveToLibrary: Boolean = false,
    val recordLocation: Boolean = false,
    val recordWeather: Boolean = false,
    val recordOrientation: Boolean = true,
    val recordLight: Boolean = false,
    val recordLunar: Boolean = true,
    val timelineChromaView: Boolean = false,
    val autoPaperEnabled: Boolean = false,
    val autoPaperTemplateId: String = "classic",
)

class UserPreferencesRepository(private val context: Context) {
    private object Keys {
        val APPEARANCE_ID = stringPreferencesKey("appearance_id")
        val INSPIRATION_MODE = stringPreferencesKey("inspiration_mode")
        val DEVELOPMENT_MODE = stringPreferencesKey("development_mode")
        val SEASONAL_DEVELOPMENT_MODE = stringPreferencesKey("seasonal_development_mode")
        val CAPTURE_FORMAT = stringPreferencesKey("capture_format")
        val REVEAL_HOUR = intPreferencesKey("reveal_hour")
        val REVEAL_MINUTE = intPreferencesKey("reveal_minute")
        val DEFAULT_FILM_PRESET_ID = stringPreferencesKey("default_film_preset_id")
        val SHUTTER_WARNING = booleanPreferencesKey("shutter_warning")
        val SAVE_TO_LIBRARY = booleanPreferencesKey("save_to_library")
        val RECORD_LOCATION = booleanPreferencesKey("record_location")
        val RECORD_WEATHER = booleanPreferencesKey("record_weather")
        val RECORD_ORIENTATION = booleanPreferencesKey("record_orientation")
        val RECORD_LIGHT = booleanPreferencesKey("record_light")
        val RECORD_LUNAR = booleanPreferencesKey("record_lunar")
        val TIMELINE_CHROMA_VIEW = booleanPreferencesKey("timeline_chroma_view")
        val AUTO_PAPER_ENABLED = booleanPreferencesKey("auto_paper_enabled")
        val AUTO_PAPER_TEMPLATE_ID = stringPreferencesKey("auto_paper_template_id")
    }

    val settingsFlow: Flow<UserSettings> = context.luminousDataStore.data.map { prefs ->
        UserSettings(
            appearance = LuminousAppearance.fromId(prefs[Keys.APPEARANCE_ID]),
            inspirationMode = InspirationMode.fromRaw(prefs[Keys.INSPIRATION_MODE]),
            developmentMode = DevelopmentMode.fromRaw(prefs[Keys.DEVELOPMENT_MODE]),
            seasonalDevelopmentMode = SeasonalDevelopmentMode.fromId(prefs[Keys.SEASONAL_DEVELOPMENT_MODE]),
            captureFormat = CaptureFormat.fromId(prefs[Keys.CAPTURE_FORMAT]),
            revealHour = prefs[Keys.REVEAL_HOUR] ?: 20,
            revealMinute = prefs[Keys.REVEAL_MINUTE] ?: 0,
            defaultFilmPresetId = prefs[Keys.DEFAULT_FILM_PRESET_ID] ?: "polaroid_sx70",
            shutterWarning = prefs[Keys.SHUTTER_WARNING] ?: false,
            saveToLibrary = prefs[Keys.SAVE_TO_LIBRARY] ?: false,
            recordLocation = prefs[Keys.RECORD_LOCATION] ?: false,
            recordWeather = prefs[Keys.RECORD_WEATHER] ?: false,
            recordOrientation = prefs[Keys.RECORD_ORIENTATION] ?: true,
            recordLight = prefs[Keys.RECORD_LIGHT] ?: false,
            recordLunar = prefs[Keys.RECORD_LUNAR] ?: true,
            timelineChromaView = prefs[Keys.TIMELINE_CHROMA_VIEW] ?: false,
            autoPaperEnabled = prefs[Keys.AUTO_PAPER_ENABLED] ?: false,
            autoPaperTemplateId = prefs[Keys.AUTO_PAPER_TEMPLATE_ID] ?: "classic",
        )
    }

    suspend fun currentSettings(): UserSettings = settingsFlow.first()

    suspend fun setAppearance(appearance: LuminousAppearance) {
        context.luminousDataStore.edit { it[Keys.APPEARANCE_ID] = appearance.id }
    }

    suspend fun setInspirationMode(mode: InspirationMode) {
        context.luminousDataStore.edit { it[Keys.INSPIRATION_MODE] = mode.rawValue }
    }

    suspend fun setDevelopmentMode(mode: DevelopmentMode) {
        context.luminousDataStore.edit { it[Keys.DEVELOPMENT_MODE] = mode.rawValue }
    }

    suspend fun setRevealTime(hour: Int, minute: Int) {
        context.luminousDataStore.edit {
            it[Keys.REVEAL_HOUR] = hour.coerceIn(0, 23)
            it[Keys.REVEAL_MINUTE] = minute.coerceIn(0, 59)
        }
    }

    suspend fun setDefaultFilmPresetId(presetId: String) {
        context.luminousDataStore.edit { it[Keys.DEFAULT_FILM_PRESET_ID] = presetId }
    }

    suspend fun setShutterWarning(enabled: Boolean) {
        context.luminousDataStore.edit { it[Keys.SHUTTER_WARNING] = enabled }
    }

    suspend fun setSaveToLibrary(enabled: Boolean) {
        context.luminousDataStore.edit { it[Keys.SAVE_TO_LIBRARY] = enabled }
    }

    suspend fun setRecordLight(enabled: Boolean) {
        context.luminousDataStore.edit { it[Keys.RECORD_LIGHT] = enabled }
    }

    suspend fun setRecordLunar(enabled: Boolean) {
        context.luminousDataStore.edit { it[Keys.RECORD_LUNAR] = enabled }
    }

    suspend fun setRecordLocation(enabled: Boolean) {
        context.luminousDataStore.edit { it[Keys.RECORD_LOCATION] = enabled }
    }

    suspend fun setRecordWeather(enabled: Boolean) {
        context.luminousDataStore.edit { it[Keys.RECORD_WEATHER] = enabled }
    }

    suspend fun setRecordOrientation(enabled: Boolean) {
        context.luminousDataStore.edit { it[Keys.RECORD_ORIENTATION] = enabled }
    }

    suspend fun setSeasonalDevelopmentMode(mode: SeasonalDevelopmentMode) {
        context.luminousDataStore.edit { it[Keys.SEASONAL_DEVELOPMENT_MODE] = mode.id }
    }

    suspend fun setCaptureFormat(format: CaptureFormat) {
        context.luminousDataStore.edit { it[Keys.CAPTURE_FORMAT] = format.id }
    }

    suspend fun setTimelineChromaView(enabled: Boolean) {
        context.luminousDataStore.edit { it[Keys.TIMELINE_CHROMA_VIEW] = enabled }
    }

    suspend fun setAutoPaperEnabled(enabled: Boolean) {
        context.luminousDataStore.edit { it[Keys.AUTO_PAPER_ENABLED] = enabled }
    }

    suspend fun setAutoPaperTemplateId(templateId: String) {
        context.luminousDataStore.edit { it[Keys.AUTO_PAPER_TEMPLATE_ID] = templateId }
    }
}
