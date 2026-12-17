package app.luminous.features.prologue

import android.content.Context
import android.content.SharedPreferences
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

object PrologueCopy {
    const val BRAND = "LUMINOUS"
    const val HEADLINE = "每天，只有一次快门机会。"
    const val FIRST_PARAGRAPH = "如同手里仅剩最后一张相纸。\n你无法预知，\n今天最好的时刻会在何时出现。"
    const val SECOND_PARAGRAPH = "一点限制，让日常不再模糊。\n在等待与取舍里，\n为今天，留住真正珍贵的一刻。"
}

enum class ProloguePresentationSource {
    AUTOMATIC,
    PREVIEW,
}

enum class PrologueDisplayState {
    HIDDEN,
    SHOWING,
    DISMISSING,
}

interface PrologueStore {
    fun getBoolean(key: String, defaultValue: Boolean): Boolean
    fun putBoolean(key: String, value: Boolean)
    fun getString(key: String): String?
    fun putString(key: String, value: String)
}

class SharedPreferencesPrologueStore(
    private val prefs: SharedPreferences,
) : PrologueStore {
    override fun getBoolean(key: String, defaultValue: Boolean): Boolean =
        prefs.getBoolean(key, defaultValue)

    override fun putBoolean(key: String, value: Boolean) {
        prefs.edit().putBoolean(key, value).apply()
    }

    override fun getString(key: String): String? =
        prefs.getString(key, null)

    override fun putString(key: String, value: String) {
        prefs.edit().putString(key, value).apply()
    }
}

class PrologueCoordinator(
    private val store: PrologueStore,
) {
    private val _isEnabled = MutableStateFlow(store.getBoolean(KEY_ENABLED, true))
    val isEnabled: StateFlow<Boolean> = _isEnabled.asStateFlow()

    private val _displayState = MutableStateFlow(PrologueDisplayState.HIDDEN)
    val displayState: StateFlow<PrologueDisplayState> = _displayState.asStateFlow()

    private val _presentationSource = MutableStateFlow(ProloguePresentationSource.AUTOMATIC)
    val presentationSource: StateFlow<ProloguePresentationSource> = _presentationSource.asStateFlow()

    private var hasEvaluatedLaunch = false

    fun setEnabled(enabled: Boolean) {
        if (_isEnabled.value == enabled) return
        _isEnabled.value = enabled
        store.putBoolean(KEY_ENABLED, enabled)
    }

    fun evaluateOnLaunch(
        todayKey: String,
        isBlockedBySpecialFlow: Boolean = false,
    ): Boolean {
        if (hasEvaluatedLaunch) return false
        hasEvaluatedLaunch = true

        if (isBlockedBySpecialFlow || !_isEnabled.value) {
            return false
        }
        val lastShownDayKey = store.getString(KEY_LAST_DAY_KEY)
        if (lastShownDayKey == todayKey) {
            return false
        }

        store.putString(KEY_LAST_DAY_KEY, todayKey)
        _presentationSource.value = ProloguePresentationSource.AUTOMATIC
        _displayState.value = PrologueDisplayState.SHOWING
        return true
    }

    fun presentPreview() {
        _presentationSource.value = ProloguePresentationSource.PREVIEW
        _displayState.value = PrologueDisplayState.SHOWING
    }

    fun markDismissed() {
        _displayState.value = PrologueDisplayState.HIDDEN
    }

    companion object {
        const val PREFS_NAME = "luminous_prologue_prefs"
        const val KEY_ENABLED = "prologue_enabled_v1"
        const val KEY_LAST_DAY_KEY = "prologue_last_day_key_v1"

        fun create(context: Context): PrologueCoordinator {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            return PrologueCoordinator(SharedPreferencesPrologueStore(prefs))
        }
    }
}
