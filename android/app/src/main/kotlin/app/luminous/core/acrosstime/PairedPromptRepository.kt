package app.luminous.core.acrosstime

import android.content.Context
import app.luminous.models.InspirationMode
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

@Serializable
data class PairedDailySelection(
    val dayKey: String,
    val format: CaptureFormat,
    val modeRaw: String,
    val candidates: List<PairedPrompt> = emptyList(),
    val selected: PairedPrompt? = null,
    val confirmed: Boolean = false,
)

/**
 * Loads the 100 Half Frame and 100 Double Exposure paired prompts from assets/shared
 * and maintains deterministic per-day, per-format selections without refresh-by-switching.
 */
class PairedPromptRepository(private val context: Context) {
    private val json = Json { ignoreUnknownKeys = true }
    private val prefs = context.getSharedPreferences("luminous_across_time_prompts", Context.MODE_PRIVATE)

    val halfFramePrompts: List<PairedPrompt> by lazy {
        loadCatalog("shared/inspiration/themes/half_frame.json")
    }

    val doubleExposurePrompts: List<PairedPrompt> by lazy {
        loadCatalog("shared/inspiration/themes/double_exposure.json")
    }

    fun promptsFor(format: CaptureFormat): List<PairedPrompt> = when (format) {
        CaptureFormat.HALF_FRAME -> halfFramePrompts
        CaptureFormat.DOUBLE_EXPOSURE -> doubleExposurePrompts
        CaptureFormat.SINGLE -> emptyList()
    }

    fun selection(dayKey: String, format: CaptureFormat, mode: InspirationMode): PairedDailySelection {
        if (!format.isAcrossTime) {
            return PairedDailySelection(dayKey = dayKey, format = format, modeRaw = mode.rawValue, confirmed = true)
        }
        val key = "sel_${dayKey}_${format.id}_${mode.rawValue}"
        prefs.getString(key, null)?.let { raw ->
            runCatching { json.decodeFromString<PairedDailySelection>(raw) }.getOrNull()?.let { return it }
        }

        if (mode == InspirationMode.FREESTYLE) {
            val free = PairedDailySelection(dayKey = dayKey, format = format, modeRaw = mode.rawValue, confirmed = true)
            persist(key, free)
            return free
        }

        val catalog = promptsFor(format)
        val recent = recentIds(format)
        var pool = catalog.filter { it.id !in recent }
        if (pool.size < 3) pool = catalog

        return if (mode == InspirationMode.CHOICE) {
            val picked = pickDistinct(pool, 3)
            val sel = PairedDailySelection(
                dayKey = dayKey,
                format = format,
                modeRaw = mode.rawValue,
                candidates = picked,
                selected = null,
                confirmed = false,
            )
            persist(key, sel)
            sel
        } else {
            val picked = pickDistinct(pool, 1).firstOrNull()
            val sel = PairedDailySelection(
                dayKey = dayKey,
                format = format,
                modeRaw = mode.rawValue,
                candidates = emptyList(),
                selected = picked,
                confirmed = true,
            )
            if (picked != null) recordUsed(picked.id, format)
            persist(key, sel)
            sel
        }
    }

    fun confirmChoice(dayKey: String, format: CaptureFormat, promptId: String): PairedDailySelection? {
        val key = "sel_${dayKey}_${format.id}_${InspirationMode.CHOICE.rawValue}"
        val current = selection(dayKey, format, InspirationMode.CHOICE)
        if (current.confirmed) return null
        val match = current.candidates.firstOrNull { it.id == promptId } ?: return null
        val updated = current.copy(selected = match, confirmed = true)
        recordUsed(match.id, format)
        persist(key, updated)
        return updated
    }

    fun rerollForDebug(dayKey: String, format: CaptureFormat, mode: InspirationMode): PairedDailySelection {
        val key = "sel_${dayKey}_${format.id}_${mode.rawValue}"
        prefs.edit().remove(key).commit()
        return selection(dayKey, format, mode)
    }

    fun clearAllSelectionsForDay(dayKey: String) {
        val prefix = "sel_${dayKey}_"
        val editor = prefs.edit()
        prefs.all.keys.filter { it.startsWith(prefix) }.forEach { editor.remove(it) }
        editor.commit()
    }

    private fun pickDistinct(pool: List<PairedPrompt>, count: Int): List<PairedPrompt> {
        val remaining = pool.shuffled().toMutableList()
        val chosen = mutableListOf<PairedPrompt>()
        while (chosen.size < count && remaining.isNotEmpty()) {
            val usedTypes = chosen.map { it.visualType }.toSet()
            val idx = remaining.indexOfFirst { it.visualType !in usedTypes }
            chosen += if (idx >= 0) remaining.removeAt(idx) else remaining.removeAt(0)
        }
        return chosen
    }

    private fun recentIds(format: CaptureFormat): Set<String> =
        prefs.getString("recent_${format.id}", null)?.split(",")?.filter { it.isNotBlank() }?.toSet() ?: emptySet()

    private fun recordUsed(id: String, format: CaptureFormat) {
        val list = prefs.getString("recent_${format.id}", null)
            ?.split(",")
            ?.filter { it.isNotBlank() && it != id }
            ?.toMutableList() ?: mutableListOf()
        list.add(0, id)
        val trimmed = list.take(90)
        prefs.edit().putString("recent_${format.id}", trimmed.joinToString(",")).apply()
    }

    private fun persist(key: String, sel: PairedDailySelection) {
        prefs.edit().putString(key, json.encodeToString(sel)).apply()
    }

    private fun loadCatalog(assetPath: String): List<PairedPrompt> = runCatching {
        context.assets.open(assetPath).bufferedReader().use { reader ->
            json.decodeFromString<List<PairedPrompt>>(reader.readText())
        }
    }.getOrDefault(emptyList())
}
