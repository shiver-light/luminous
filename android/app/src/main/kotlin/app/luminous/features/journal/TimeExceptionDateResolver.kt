package app.luminous.features.journal

import android.content.Context
import android.content.SharedPreferences
import app.luminous.core.auth.DisplayNameResolver
import app.luminous.core.auth.PartnerProfile
import app.luminous.core.auth.UserProfile
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.time.LocalDate

enum class TimeExceptionQuoteCategory {
    CLASSIC,
    SELF_BIRTHDAY,
    PARTNER_BIRTHDAY,
    SHARED_BIRTHDAY,
}

data class TimeExceptionResolvedEntry(
    val dateKey: String,
    val eggIds: List<String>,
    val primaryEggId: String,
    val category: TimeExceptionQuoteCategory,
    val selfBirthdayMonth: Int? = null,
    val selfBirthdayDay: Int? = null,
    val partnerBirthdayMonth: Int? = null,
    val partnerBirthdayDay: Int? = null,
)

@Serializable
data class TimeExceptionBirthdayEffectiveState(
    val lastMonthDay: String? = null,
    val effectiveFromDayKey: String? = null,
    val clearedOnDayKey: String? = null,
)

class TimeExceptionDateResolver(
    private val prefs: SharedPreferences,
    private val json: Json = Json { ignoreUnknownKeys = true },
) {
    fun syncSelfBirthdayEffectiveState(
        userId: String,
        month: Int?,
        day: Int?,
        todayKey: String,
    ) {
        val key = "te_self_bday_eff_v1_$userId"
        val state = loadState(key)
        if (month == null || day == null || !DisplayNameResolver.isValidBirthday(month, day)) {
            val next = state.copy(
                clearedOnDayKey = if (state.lastMonthDay != null) todayKey else state.clearedOnDayKey,
                lastMonthDay = null,
                effectiveFromDayKey = null,
            )
            saveState(next, key)
            return
        }
        val monthDay = "%02d-%02d".format(month, day)
        if (state.lastMonthDay != monthDay) {
            val isFirstEver = state.lastMonthDay == null && state.clearedOnDayKey != todayKey
            val next = state.copy(
                lastMonthDay = monthDay,
                effectiveFromDayKey = if (isFirstEver) todayKey else nextDayKey(todayKey),
            )
            saveState(next, key)
        }
    }

    fun syncPartnerBirthdayEffectiveState(
        userId: String,
        pairingId: String?,
        month: Int?,
        day: Int?,
        shareBirthday: Boolean,
        todayKey: String,
    ) {
        val key = "te_partner_bday_eff_v1_$userId"
        if (pairingId.isNullOrBlank() || !shareBirthday || month == null || day == null ||
            !DisplayNameResolver.isValidBirthday(month, day)
        ) {
            prefs.edit().remove(key).apply()
            return
        }
        val state = loadState(key)
        val scoped = "$pairingId:${"%02d-%02d".format(month, day)}"
        if (state.lastMonthDay != scoped) {
            val isFirstForPairing = state.lastMonthDay == null || !state.lastMonthDay.startsWith("$pairingId:")
            val next = state.copy(
                lastMonthDay = scoped,
                effectiveFromDayKey = if (isFirstForPairing) todayKey else nextDayKey(todayKey),
            )
            saveState(next, key)
        }
    }

    fun resolveEntry(
        calendarDayKey: String,
        todayKey: String,
        userId: String,
        userProfile: UserProfile,
        partnerProfile: PartnerProfile?,
        pairingId: String?,
        isPaired: Boolean,
    ): TimeExceptionResolvedEntry? {
        if (calendarDayKey.length < 10) return null
        val targetMonthDay = calendarDayKey.takeLast(5)
        val currentYear = todayKey.take(4).toIntOrNull() ?: 2026

        syncSelfBirthdayEffectiveState(
            userId = userId,
            month = userProfile.birthdayMonth,
            day = userProfile.birthdayDay,
            todayKey = todayKey,
        )
        syncPartnerBirthdayEffectiveState(
            userId = userId,
            pairingId = if (isPaired) pairingId else null,
            month = partnerProfile?.birthdayMonth,
            day = partnerProfile?.birthdayDay,
            shareBirthday = partnerProfile?.shareBirthday == true,
            todayKey = todayKey,
        )

        val matchedEggIds = mutableListOf<String>()
        TimeExceptionSpecialDate.eggIdForCalendarDayKey(calendarDayKey)?.let { matchedEggIds.add(it) }

        var selfMatches = false
        if (userProfile.birthdayMonth != null && userProfile.birthdayDay != null &&
            DisplayNameResolver.isValidBirthday(userProfile.birthdayMonth, userProfile.birthdayDay, userProfile.birthdayYear)
        ) {
            val eff = loadState("te_self_bday_eff_v1_$userId")
            val effFrom = eff.effectiveFromDayKey
            val isEffectiveToday = TimeExceptionPolicy.isUnlimited || (effFrom != null && todayKey >= effFrom)
            if (isEffectiveToday) {
                if (effectiveMonthDay(userProfile.birthdayMonth, userProfile.birthdayDay, currentYear) == targetMonthDay) {
                    selfMatches = true
                    matchedEggIds.add("self_birthday")
                }
            }
        }

        var partnerMatches = false
        if (isPaired && partnerProfile != null && partnerProfile.hasSharedBirthday &&
            partnerProfile.birthdayMonth != null && partnerProfile.birthdayDay != null
        ) {
            val eff = loadState("te_partner_bday_eff_v1_$userId")
            val effFrom = eff.effectiveFromDayKey
            val isEffectiveToday = TimeExceptionPolicy.isUnlimited || (effFrom != null && todayKey >= effFrom)
            if (isEffectiveToday) {
                if (effectiveMonthDay(partnerProfile.birthdayMonth, partnerProfile.birthdayDay, currentYear) == targetMonthDay) {
                    partnerMatches = true
                    matchedEggIds.add("partner_birthday")
                }
            }
        }

        if (matchedEggIds.isEmpty()) return null

        val category = when {
            selfMatches && partnerMatches &&
                userProfile.birthdayMonth == partnerProfile?.birthdayMonth &&
                userProfile.birthdayDay == partnerProfile?.birthdayDay -> TimeExceptionQuoteCategory.SHARED_BIRTHDAY
            selfMatches -> TimeExceptionQuoteCategory.SELF_BIRTHDAY
            partnerMatches -> TimeExceptionQuoteCategory.PARTNER_BIRTHDAY
            else -> TimeExceptionQuoteCategory.CLASSIC
        }

        val primaryEggId = when (category) {
            TimeExceptionQuoteCategory.SHARED_BIRTHDAY,
            TimeExceptionQuoteCategory.SELF_BIRTHDAY -> "self_birthday"
            TimeExceptionQuoteCategory.PARTNER_BIRTHDAY -> "partner_birthday"
            TimeExceptionQuoteCategory.CLASSIC -> matchedEggIds.first()
        }

        return TimeExceptionResolvedEntry(
            dateKey = targetMonthDay,
            eggIds = matchedEggIds,
            primaryEggId = primaryEggId,
            category = category,
            selfBirthdayMonth = userProfile.birthdayMonth,
            selfBirthdayDay = userProfile.birthdayDay,
            partnerBirthdayMonth = partnerProfile?.birthdayMonth,
            partnerBirthdayDay = partnerProfile?.birthdayDay,
        )
    }

    private fun loadState(key: String): TimeExceptionBirthdayEffectiveState {
        val raw = prefs.getString(key, null) ?: return TimeExceptionBirthdayEffectiveState()
        return runCatching { json.decodeFromString<TimeExceptionBirthdayEffectiveState>(raw) }
            .getOrDefault(TimeExceptionBirthdayEffectiveState())
    }

    private fun saveState(state: TimeExceptionBirthdayEffectiveState, key: String) {
        prefs.edit().putString(key, json.encodeToString(state)).apply()
    }

    companion object {
        fun effectiveMonthDay(month: Int, day: Int, inYear: Int): String =
            if (month == 2 && day == 29 && !isLeapYear(inYear)) "02-28" else "%02d-%02d".format(month, day)

        fun isLeapYear(year: Int): Boolean =
            (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0)

        fun nextDayKey(afterDayKey: String): String =
            runCatching { LocalDate.parse(afterDayKey).plusDays(1).toString() }.getOrDefault(afterDayKey)
    }
}

@Serializable
data class SharedBirthdayQuoteEntry(
    val id: String,
    val language: String,
    val type: String,
    val lines: List<String>,
    val author: String? = null,
    val work: String,
)

@Serializable
data class SharedBirthdayQuotesCatalog(
    val version: Int = 2,
    val category: String = "birthday",
    val quotes: List<SharedBirthdayQuoteEntry> = emptyList(),
)

class TimeExceptionTextResolver(
    private val context: Context?,
    private val prefs: SharedPreferences,
    private val json: Json = Json { ignoreUnknownKeys = true },
    private val catalogOverride: SharedBirthdayQuotesCatalog? = null,
) {
    private val cachedCatalog: SharedBirthdayQuotesCatalog? by lazy {
        catalogOverride ?: runCatching {
            context?.assets?.open("shared/time_exception/quotes.json")?.bufferedReader()?.use { reader ->
                json.decodeFromString<SharedBirthdayQuotesCatalog>(reader.readText())
            }
        }.getOrNull()
    }

    fun nextBirthdayQuote(): SharedBirthdayQuoteEntry {
        migrateLegacyQuoteCacheIfNeeded()
        val quotes = cachedCatalog?.quotes?.takeIf { it.isNotEmpty() } ?: listOf(FALLBACK_QUOTE)
        val byId = quotes.associateBy { it.id }

        val storedBagRaw = prefs.getString(KEY_BAG, null)
        var bag = storedBagRaw?.split(",")?.map { it.trim() }?.filter { it in byId }?.toMutableList()
            ?: mutableListOf()
        val lastId = prefs.getString(KEY_LAST_ID, null)
        if (bag.isEmpty()) {
            val ids = quotes.map { it.id }.shuffled().toMutableList()
            if (ids.size > 1 && lastId != null && ids.first() == lastId) {
                val second = ids[1]
                ids[1] = ids[0]
                ids[0] = second
            }
            bag = ids
        }

        val nextId = bag.removeAt(0)
        prefs.edit()
            .putString(KEY_BAG, bag.joinToString(","))
            .putString(KEY_LAST_ID, nextId)
            .apply()
        return byId[nextId] ?: FALLBACK_QUOTE
    }

    fun toExceptionQuote(entry: SharedBirthdayQuoteEntry): ExceptionQuote {
        val joined = entry.lines.joinToString("\n")
        val lang = when (entry.language) {
            "zh-Hant" -> ExceptionLanguage.TRADITIONAL_CHINESE
            "en" -> ExceptionLanguage.ENGLISH
            else -> ExceptionLanguage.SIMPLIFIED_CHINESE
        }
        val style = when {
            entry.lines.size >= 4 || joined.length >= 40 -> ExceptionTypeStyle.LONG
            entry.lines.size >= 3 || joined.length >= 28 -> ExceptionTypeStyle.MEDIUM
            else -> ExceptionTypeStyle.SHORT
        }
        var authorAttr: String? = null
        var workAttr: String? = null
        val attribution = if (lang == ExceptionLanguage.ENGLISH && !entry.author.isNullOrBlank()) {
            authorAttr = entry.author
            workAttr = entry.work
            "${entry.author}\n${entry.work}"
        } else if (!entry.author.isNullOrBlank()) {
            "${entry.author}《${entry.work}》"
        } else {
            "《${entry.work}》"
        }
        return ExceptionQuote(
            id = entry.id,
            text = joined,
            attribution = attribution,
            language = lang,
            typographyStyle = style,
            preferredLineBreaks = joined,
            authorAttribution = authorAttr,
            workAttribution = workAttr,
        )
    }

    fun resolvePresentation(
        entry: TimeExceptionResolvedEntry,
        fallbackStore: TimeExceptionContentStore,
    ): ExceptionPresentation {
        if (entry.category == TimeExceptionQuoteCategory.CLASSIC) {
            return fallbackStore.drawNext()
        }
        val chosen = nextBirthdayQuote()
        val base = fallbackStore.drawNext()
        return ExceptionPresentation(
            quote = toExceptionQuote(chosen),
            dismissal = base.dismissal,
        )
    }

    private fun migrateLegacyQuoteCacheIfNeeded() {
        if (prefs.getBoolean(KEY_MIGRATED_V2, false)) return
        val editor = prefs.edit()
        for (k in prefs.all.keys) {
            if (k.startsWith("te_first_discovery_v1_") || k.startsWith("te_last_template_v1_")) {
                editor.remove(k)
            }
        }
        editor.putBoolean(KEY_MIGRATED_V2, true).apply()
    }

    companion object {
        private const val KEY_BAG = "te_birthday_shuffle_bag_v2"
        private const val KEY_LAST_ID = "te_birthday_last_id_v2"
        private const val KEY_MIGRATED_V2 = "te_birthday_v2_migrated"

        val FALLBACK_QUOTE = SharedBirthdayQuoteEntry(
            id = "BIRTHDAY_01",
            language = "zh-Hans",
            type = "literature",
            lines = listOf("这世界之所以会有无主的东西，", "就因为有人失去了记忆。"),
            author = "王小波",
            work = "万寿寺",
        )
    }
}
