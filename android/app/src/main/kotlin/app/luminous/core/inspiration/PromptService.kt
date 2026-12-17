package app.luminous.core.inspiration

import app.luminous.core.shutter.DailyPromptValidator
import app.luminous.core.storage.db.DailyPromptDao
import app.luminous.core.storage.db.DailyPromptEntity
import app.luminous.core.time.Clock
import app.luminous.core.time.DayKeyProvider
import app.luminous.core.time.SystemClock
import app.luminous.models.DailyPromptRecord
import app.luminous.models.InspirationMode
import app.luminous.models.PhotoPrompt
import app.luminous.models.ThemeType
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlin.random.Random

object ThemeSelectionConfig {
    val groupWeights: List<Pair<String, Int>> = listOf(
        "poetry" to 22,
        "color" to 14,
        "emotion" to 9,
        "geometry" to 10,
        "light" to 10,
        "constraint" to 9,
        "walk" to 6,
        "texture" to 5,
        "symbol" to 5,
        "narrative" to 5,
        "other" to 5,
    )
    const val RECENT_DAY_COUNT = 90
    const val SPECIAL_PERCENT = 3
}

class InspirationEngine(
    private val themes: List<PhotoPrompt>,
    private val randomIndex: (Int) -> Int = { bound -> Random.nextInt(bound) },
) {
    fun choose(
        count: Int,
        recentIds: Set<String> = emptySet(),
        yesterdayType: ThemeType? = null,
        recentWalkSubtypes: Set<String> = emptySet(),
    ): List<PhotoPrompt> {
        val chosen = mutableListOf<PhotoPrompt>()
        for (index in 0 until count) {
            val chosenIds = chosen.map { it.id }.toSet()
            val excluded = recentIds + chosenIds
            var pool = themes.filter { it.id !in excluded && it.isSpecial != true }
            if (pool.isEmpty()) {
                pool = themes.filter { it.id !in chosenIds && it.isSpecial != true }
            }
            if (pool.isEmpty()) {
                pool = themes.filter { it.id !in chosenIds }
            }
            if (pool.isEmpty()) break

            if (index == 0 && bounded(100) < ThemeSelectionConfig.SPECIAL_PERCENT) {
                val specials = themes.filter { it.isSpecial == true && it.id !in excluded }
                if (specials.isNotEmpty()) {
                    chosen += specials[bounded(specials.size)]
                    continue
                }
            }

            val chosenTypes = chosen.map { ThemeType.fromRaw(it.type) }.toSet()
            val distinct = pool.filter { ThemeType.fromRaw(it.type) !in chosenTypes }
            if (distinct.isNotEmpty()) pool = distinct

            if (yesterdayType == ThemeType.WALK) {
                val nonWalk = pool.filter { ThemeType.fromRaw(it.type) != ThemeType.WALK }
                if (nonWalk.isNotEmpty()) pool = nonWalk
            } else if (index == 0 && yesterdayType != null) {
                val otherTypes = pool.filter { ThemeType.fromRaw(it.type) != yesterdayType }
                if (otherTypes.isNotEmpty()) pool = otherTypes
            }

            if (recentWalkSubtypes.isNotEmpty()) {
                val filteredWalk = pool.filter { candidate ->
                    if (ThemeType.fromRaw(candidate.type) != ThemeType.WALK) return@filter true
                    val sub = candidate.subtype ?: candidate.visual?.subtype.orEmpty()
                    sub !in recentWalkSubtypes
                }
                if (filteredWalk.any { ThemeType.fromRaw(it.type) == ThemeType.WALK }) {
                    pool = filteredWalk
                }
            }

            chosen += weightedChoice(pool)
        }
        return chosen
    }

    private fun weightedChoice(pool: List<PhotoPrompt>): PhotoPrompt {
        val groups = ThemeSelectionConfig.groupWeights.filter { (group, _) ->
            pool.any { (it.group ?: ThemeType.fromRaw(it.type).group) == group }
        }
        val total = groups.sumOf { it.second }
        if (total <= 0) return pool[bounded(pool.size)]

        var position = bounded(total)
        for ((group, weight) in groups) {
            if (position < weight) {
                val options = pool.filter { (it.group ?: ThemeType.fromRaw(it.type).group) == group }
                return options[bounded(options.size)]
            }
            position -= weight
        }
        return pool[bounded(pool.size)]
    }

    private fun bounded(upperBound: Int): Int =
        if (upperBound <= 1) 0 else randomIndex(upperBound).coerceIn(0, upperBound - 1)
}

interface PromptStore {
    suspend fun getByDayKey(dayKey: String): DailyPromptRecord?
    suspend fun getRecent(limit: Int): List<DailyPromptRecord>
    suspend fun insert(record: DailyPromptRecord)
    suspend fun update(record: DailyPromptRecord)
    suspend fun deleteByDayKey(dayKey: String)
}

class RoomPromptStore(private val dao: DailyPromptDao) : PromptStore {
    private val json = Json { ignoreUnknownKeys = true }

    override suspend fun getByDayKey(dayKey: String): DailyPromptRecord? =
        dao.getByDayKey(dayKey)?.toRecord()

    override suspend fun getRecent(limit: Int): List<DailyPromptRecord> =
        dao.getRecent(limit).map { it.toRecord() }

    override suspend fun insert(record: DailyPromptRecord) {
        dao.insert(record.toEntity())
    }

    override suspend fun update(record: DailyPromptRecord) {
        dao.update(record.toEntity())
    }

    override suspend fun deleteByDayKey(dayKey: String) {
        dao.deleteByDayKey(dayKey)
    }

    private fun DailyPromptEntity.toRecord(): DailyPromptRecord {
        val parsedPrompt = selectedThemeJson?.let {
            runCatching { json.decodeFromString<PhotoPrompt>(it) }.getOrNull()
        } ?: PhotoPrompt(id = promptId, title = title, hint = hint, type = ThemeType.POETRY.rawValue)

        val parsedCandidates = candidatesJson?.let {
            runCatching { json.decodeFromString<List<PhotoPrompt>>(it) }.getOrNull()
        } ?: emptyList()

        return DailyPromptRecord(
            dayKey = dayKey,
            mode = InspirationMode.fromRaw(modeRaw),
            prompt = parsedPrompt,
            candidates = parsedCandidates,
            isConfirmed = confirmedAtEpochMillis != null,
            createdAtEpochMillis = createdAtEpochMillis,
        )
    }

    private fun DailyPromptRecord.toEntity(): DailyPromptEntity =
        DailyPromptEntity(
            dayKey = dayKey,
            promptId = prompt.id,
            title = prompt.title,
            hint = prompt.hint,
            modeRaw = mode.rawValue,
            selectedThemeJson = json.encodeToString(prompt),
            candidatesJson = if (candidates.isEmpty()) null else json.encodeToString(candidates),
            createdAtEpochMillis = createdAtEpochMillis,
            confirmedAtEpochMillis = if (isConfirmed) createdAtEpochMillis else null,
        )
}

sealed class PromptException(override val message: String) : Exception(message) {
    data object Unavailable : PromptException("今日命题暂时无法读取，请稍后重试。")
    data object NotCandidate : PromptException("所选命题不属于今日候选。")
    data object AlreadyConfirmed : PromptException("今日命题已确认，不能更换。")
    data object ShutterConsumed : PromptException("今日已拍摄。请先重置今日快门与作品，才能重抽主题。")
    data object FreestyleNoTheme : PromptException("自由灵感没有每日主题，无需重抽。")
}

class PromptService(
    private val store: PromptStore,
    private val prompts: List<PhotoPrompt>,
    private val preferredModeProvider: suspend () -> InspirationMode,
    private val clock: Clock = SystemClock,
    private val dayKeys: DayKeyProvider = DayKeyProvider(),
    private val randomIndex: (Int) -> Int = { bound -> Random.nextInt(bound) },
) : DailyPromptValidator {

    suspend fun today(): DailyPromptRecord {
        val now = clock.now()
        val key = dayKeys.key(now)
        store.getByDayKey(key)?.let { return it }

        val mode = preferredModeProvider()
        val recent = store.getRecent(ThemeSelectionConfig.RECENT_DAY_COUNT)
        val recentIds = recent.flatMap { rec ->
            buildList {
                add(rec.prompt.id)
                addAll(rec.candidates.map { it.id })
            }
        }.toSet()
        val yesterdayType = recent.firstOrNull()?.prompt?.type?.let { ThemeType.fromRaw(it) }
        val recentWalkSubtypes = recent
            .map { it.prompt }
            .filter { ThemeType.fromRaw(it.type) == ThemeType.WALK }
            .take(3)
            .mapNotNull { it.subtype ?: it.visual?.subtype }
            .toSet()

        val engine = InspirationEngine(themes = prompts, randomIndex = randomIndex)
        val count = if (mode == InspirationMode.CHOICE) 3 else 1
        val chosen = engine.choose(
            count = count,
            recentIds = recentIds,
            yesterdayType = yesterdayType,
            recentWalkSubtypes = recentWalkSubtypes,
        )
        val primary = chosen.firstOrNull() ?: throw PromptException.Unavailable

        val record = DailyPromptRecord(
            dayKey = key,
            mode = mode,
            prompt = primary,
            candidates = if (mode == InspirationMode.CHOICE) chosen else emptyList(),
            isConfirmed = mode != InspirationMode.CHOICE,
            createdAtEpochMillis = now.toEpochMilli(),
        )
        store.insert(record)
        return record
    }

    suspend fun confirmChoice(promptId: String): DailyPromptRecord {
        val key = dayKeys.key(clock.now())
        val existing = store.getByDayKey(key) ?: today()
        if (existing.isConfirmed) throw PromptException.AlreadyConfirmed
        val selected = existing.candidates.firstOrNull { it.id == promptId }
            ?: throw PromptException.NotCandidate
        val updated = existing.copy(
            prompt = selected,
            isConfirmed = true,
        )
        store.update(updated)
        return updated
    }

    suspend fun regenerateToday(isShutterConsumed: Boolean = false): DailyPromptRecord {
        if (isShutterConsumed) throw PromptException.ShutterConsumed
        val current = today()
        if (current.mode == InspirationMode.FREESTYLE) throw PromptException.FreestyleNoTheme
        val key = dayKeys.key(clock.now())
        store.deleteByDayKey(key)
        return today()
    }

    override suspend fun validateBeforeClaim(dayKey: String): Boolean {
        val daily = today()
        if (daily.dayKey != dayKey) return false
        return daily.mode != InspirationMode.CHOICE || daily.selectedPrompt != null
    }
}
