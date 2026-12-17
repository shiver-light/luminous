package app.luminous.features.journal

import android.content.Context
import android.content.SharedPreferences
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.util.UUID
import kotlin.random.Random

enum class ExceptionLanguage {
    SIMPLIFIED_CHINESE,
    TRADITIONAL_CHINESE,
    JAPANESE,
    ENGLISH,
    FRENCH,
}

enum class ExceptionTypeStyle {
    SHORT,
    MEDIUM,
    LONG,
}

data class ExceptionQuote(
    val id: String,
    val text: String,
    val attribution: String,
    val language: ExceptionLanguage,
    val typographyStyle: ExceptionTypeStyle,
    val preferredLineBreaks: String,
    val authorAttribution: String? = null,
    val workAttribution: String? = null,
) {
    val isOriginal: Boolean get() = attribution == "L"

    companion object {
        val ALL: List<ExceptionQuote> = listOf(
            ExceptionQuote(
                id = "01",
                text = "不如我哋由頭嚟過。",
                attribution = "春光乍泄",
                language = ExceptionLanguage.TRADITIONAL_CHINESE,
                typographyStyle = ExceptionTypeStyle.SHORT,
                preferredLineBreaks = "不如我哋由頭嚟過。",
            ),
            ExceptionQuote(
                id = "02",
                text = "Meet me in Montauk.",
                attribution = "Eternal Sunshine of the Spotless Mind",
                language = ExceptionLanguage.ENGLISH,
                typographyStyle = ExceptionTypeStyle.SHORT,
                preferredLineBreaks = "Meet me in Montauk.",
            ),
            ExceptionQuote(
                id = "03",
                text = "今度は今度。今は今。",
                attribution = "PERFECT DAYS",
                language = ExceptionLanguage.JAPANESE,
                typographyStyle = ExceptionTypeStyle.SHORT,
                preferredLineBreaks = "今度は今度。\n今は今。",
            ),
            ExceptionQuote(
                id = "04",
                text = "Pas de souvenirs. Pas de projets.",
                attribution = "La Jetée",
                language = ExceptionLanguage.FRENCH,
                typographyStyle = ExceptionTypeStyle.MEDIUM,
                preferredLineBreaks = "Pas de souvenirs.\nPas de projets.",
            ),
            ExceptionQuote(
                id = "05",
                text = "没有人知道今天发生过两次。",
                attribution = "L",
                language = ExceptionLanguage.SIMPLIFIED_CHINESE,
                typographyStyle = ExceptionTypeStyle.MEDIUM,
                preferredLineBreaks = "没有人知道\n今天发生过两次。",
            ),
            ExceptionQuote(
                id = "06",
                text = "今天，可以再发生一次。",
                attribution = "L",
                language = ExceptionLanguage.SIMPLIFIED_CHINESE,
                typographyStyle = ExceptionTypeStyle.SHORT,
                preferredLineBreaks = "今天，可以再发生一次。",
            ),
            ExceptionQuote(
                id = "07",
                text = "世界刚刚走了一会儿神。",
                attribution = "L",
                language = ExceptionLanguage.SIMPLIFIED_CHINESE,
                typographyStyle = ExceptionTypeStyle.SHORT,
                preferredLineBreaks = "世界刚刚走了一会儿神。",
            ),
            ExceptionQuote(
                id = "08",
                text = "我们在时间之外见面。",
                attribution = "L",
                language = ExceptionLanguage.SIMPLIFIED_CHINESE,
                typographyStyle = ExceptionTypeStyle.SHORT,
                preferredLineBreaks = "我们在时间之外见面。",
            ),
            ExceptionQuote(
                id = "09",
                text = "为了寻找你，我搬进鸟的眼睛，经常盯着路过的风。",
                attribution = "路边野餐",
                language = ExceptionLanguage.SIMPLIFIED_CHINESE,
                typographyStyle = ExceptionTypeStyle.LONG,
                preferredLineBreaks = "为了寻找你，\n我搬进鸟的眼睛，\n经常盯着路过的风。",
            ),
            ExceptionQuote(
                id = "10",
                text = "如果有多一張船飛，你會唔會同我一齊走？",
                attribution = "花樣年華",
                language = ExceptionLanguage.TRADITIONAL_CHINESE,
                typographyStyle = ExceptionTypeStyle.LONG,
                preferredLineBreaks = "如果有多一張船飛，\n你會唔會同我一齊走？",
            ),
            ExceptionQuote(
                id = "11",
                text = "Baby, you are gonna miss that plane.",
                attribution = "Before Sunset",
                language = ExceptionLanguage.ENGLISH,
                typographyStyle = ExceptionTypeStyle.MEDIUM,
                preferredLineBreaks = "Baby, you are gonna\nmiss that plane.",
            ),
            ExceptionQuote(
                id = "12",
                text = "如果记忆也是一个罐头的话，我希望这一罐罐头不会过期。",
                attribution = "重庆森林",
                language = ExceptionLanguage.SIMPLIFIED_CHINESE,
                typographyStyle = ExceptionTypeStyle.LONG,
                preferredLineBreaks = "如果记忆也是一个罐头的话，\n我希望这一罐罐头不会过期。",
            ),
        )
    }
}

data class DismissPhrase(
    val id: String,
    val text: String,
) {
    companion object {
        val ALL: List<DismissPhrase> = listOf(
            DismissPhrase(id = "01", text = "Forgot it."),
            DismissPhrase(id = "02", text = "Nevermind."),
            DismissPhrase(id = "03", text = "Let it be."),
            DismissPhrase(id = "04", text = "As it was."),
            DismissPhrase(id = "05", text = "Not this time."),
            DismissPhrase(id = "06", text = "Let it go."),
        )
    }
}

data class ExceptionPresentation(
    val presentationId: String = UUID.randomUUID().toString(),
    val quote: ExceptionQuote,
    val dismissal: DismissPhrase,
)

@Serializable
data class ShuffleBagState(
    val poolVersion: Int,
    val poolIds: List<String>,
    val remainingIds: List<String>,
    val lastDisplayedId: String? = null,
)

interface ShuffleBagStorage {
    fun read(key: String): String?
    fun write(key: String, value: String)
}

class SharedPrefsShuffleBagStorage(
    private val prefs: SharedPreferences,
) : ShuffleBagStorage {
    override fun read(key: String): String? = prefs.getString(key, null)
    override fun write(key: String, value: String) {
        prefs.edit().putString(key, value).apply()
    }
}

class TimeExceptionShuffleBag(
    private val storageKey: String,
    private val version: Int = 1,
    private val ids: List<String>,
    private val storage: ShuffleBagStorage,
    private val randomIndex: (Int) -> Int = { bound -> Random.nextInt(bound) },
) {
    private val json = Json { ignoreUnknownKeys = true }
    private val lock = Any()

    fun nextId(): String? = synchronized(lock) {
        val validIds = ids.distinct()
        if (validIds.isEmpty()) return null

        val stored = storage.read(storageKey)?.let { raw ->
            runCatching { json.decodeFromString<ShuffleBagState>(raw) }.getOrNull()
        }
        var state = stored ?: ShuffleBagState(
            poolVersion = version,
            poolIds = validIds,
            remainingIds = emptyList(),
            lastDisplayedId = null,
        )

        if (state.poolVersion != version || state.poolIds != validIds) {
            val validSet = validIds.toSet()
            val seen = mutableSetOf<String>()
            val migratedRemaining = state.remainingIds.filter { it in validSet && seen.add(it) }
            val newIds = validIds.filter { it !in state.poolIds && it !in seen }
            state = state.copy(
                poolVersion = version,
                poolIds = validIds,
                remainingIds = migratedRemaining + newIds,
                lastDisplayedId = state.lastDisplayedId?.takeIf { it in validSet },
            )
        }

        val remaining = state.remainingIds.toMutableList()
        if (remaining.isEmpty()) {
            remaining.addAll(shuffled(validIds))
            if (remaining.size > 1 && remaining[0] == state.lastDisplayedId) {
                val altIdx = remaining.indexOfFirst { it != state.lastDisplayedId }
                if (altIdx > 0) {
                    val tmp = remaining[0]
                    remaining[0] = remaining[altIdx]
                    remaining[altIdx] = tmp
                }
            }
        }

        val next = remaining.removeAt(0)
        val updated = state.copy(
            remainingIds = remaining,
            lastDisplayedId = next,
        )
        storage.write(storageKey, json.encodeToString(updated))
        return next
    }

    private fun shuffled(values: List<String>): List<String> {
        val result = values.toMutableList()
        if (result.size <= 1) return result
        for (index in result.size - 1 downTo 1) {
            val draw = randomIndex(index + 1).coerceIn(0, index)
            val tmp = result[index]
            result[index] = result[draw]
            result[draw] = tmp
        }
        return result
    }
}

class TimeExceptionContentStore(
    storage: ShuffleBagStorage,
    monologueRandomIndex: (Int) -> Int = { bound -> Random.nextInt(bound) },
    dismissalRandomIndex: (Int) -> Int = { bound -> Random.nextInt(bound) },
) {
    private val quoteBag = TimeExceptionShuffleBag(
        storageKey = KEY_QUOTES,
        version = POOL_VERSION,
        ids = ExceptionQuote.ALL.map { it.id },
        storage = storage,
        randomIndex = monologueRandomIndex,
    )
    private val dismissalBag = TimeExceptionShuffleBag(
        storageKey = KEY_DISMISSALS,
        version = POOL_VERSION,
        ids = DismissPhrase.ALL.map { it.id },
        storage = storage,
        randomIndex = dismissalRandomIndex,
    )

    fun drawNext(): ExceptionPresentation {
        val quoteId = quoteBag.nextId()
        val dismissalId = dismissalBag.nextId()
        val quote = ExceptionQuote.ALL.firstOrNull { it.id == quoteId } ?: ExceptionQuote.ALL.first()
        val dismissal = DismissPhrase.ALL.firstOrNull { it.id == dismissalId } ?: DismissPhrase.ALL.first()
        return ExceptionPresentation(
            quote = quote,
            dismissal = dismissal,
        )
    }

    companion object {
        private const val PREFS_NAME = "luminous_time_exception_bags"
        private const val KEY_QUOTES = "shuffle_bag_quotes"
        private const val KEY_DISMISSALS = "shuffle_bag_dismissals"
        private const val POOL_VERSION = 1

        fun create(context: Context): TimeExceptionContentStore {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            return TimeExceptionContentStore(SharedPrefsShuffleBagStorage(prefs))
        }
    }
}
