package app.luminous.features.journal

import android.content.Context
import android.content.SharedPreferences
import app.luminous.BuildConfig
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.time.Instant
import java.util.UUID

enum class TimeExceptionAction {
    RESET_SHUTTER,
    RESELECT_INSPIRATION,
}

object TimeExceptionPolicy {
    const val isEnabled: Boolean = true

    val isUnlimited: Boolean
        get() = BuildConfig.DEBUG

    val shouldTrackUsage: Boolean
        get() = true

    val shouldShowTimeMarks: Boolean
        get() = true

    const val maximumDailyUsage: Int = 7
}

data class TimeExceptionSpecialDate(
    val id: String,
    val dayKey: String,
) {
    companion object {
        val ALL: List<TimeExceptionSpecialDate> = listOf(
            TimeExceptionSpecialDate("egg_01", "1991-11-01"),
            TimeExceptionSpecialDate("egg_02", "2002-04-29"),
            TimeExceptionSpecialDate("egg_03", "1966-06-09"),
            TimeExceptionSpecialDate("egg_04", "1965-05-21"),
            TimeExceptionSpecialDate("egg_05", "2023-11-05"),
        )

        fun eggIdForCalendarDayKey(dayKey: String): String? =
            ALL.firstOrNull { it.dayKey == dayKey }?.id
    }
}

@Serializable
enum class TimeExceptionUsageStatus {
    PENDING,
    COMMITTED,
    CANCELLED,
}

@Serializable
data class TimeExceptionUsageOperation(
    val operationId: String,
    val userId: String,
    val dayKey: String,
    val eggId: String,
    val eggIds: List<String> = emptyList(),
    val dateKey: String? = null,
    val action: String,
    val status: TimeExceptionUsageStatus,
    val createdAtUtc: String,
)

@Serializable
data class TimeExceptionDayUsage(
    val userId: String,
    val dayKey: String,
    val usedEggIds: List<String>,
    val usedDateKeys: List<String> = emptyList(),
    val committedOperationIds: List<String> = emptyList(),
)

class TimeExceptionUsageStore(
    private val prefs: SharedPreferences,
    private val isUnlimitedOverride: Boolean? = null,
    private val json: Json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
    },
) {
    private val isUnlimited: Boolean
        get() = isUnlimitedOverride ?: TimeExceptionPolicy.isUnlimited

    private val shouldTrackUsage: Boolean
        get() = TimeExceptionPolicy.shouldTrackUsage

    fun resolvedUserId(authenticatedUserId: String?): String {
        val localId = prefs.getString(KEY_LOCAL_USER_ID, null)?.takeIf { it.isNotBlank() }
            ?: "local-${UUID.randomUUID().toString().lowercase()}".also {
                prefs.edit().putString(KEY_LOCAL_USER_ID, it).apply()
            }

        if (authenticatedUserId.isNullOrBlank()) {
            return localId
        }

        val migrationKey = "${KEY_MIGRATED_PREFIX}_$authenticatedUserId"
        if (!prefs.getBoolean(migrationKey, false)) {
            migrateLocalUsage(fromUserId = localId, toUserId = authenticatedUserId)
            prefs.edit().putBoolean(migrationKey, true).apply()
        }
        return authenticatedUserId
    }

    @Synchronized
    fun canUse(entry: TimeExceptionResolvedEntry, dayKey: String, userId: String): Boolean {
        if (isUnlimited) return true
        val usedEggs = usedEggIds(dayKey, userId)
        if (entry.eggIds.any { it in usedEggs }) return false
        if (entry.dateKey in usedDateKeys(dayKey, userId)) return false
        return usedCount(dayKey, userId) < TimeExceptionPolicy.maximumDailyUsage
    }

    @Synchronized
    fun canUse(eggId: String, dayKey: String, userId: String): Boolean {
        if (isUnlimited) return true
        val validIds = TimeExceptionSpecialDate.ALL.map { it.id }.toSet() + setOf("self_birthday", "partner_birthday")
        if (eggId !in validIds) return false
        val used = usedEggIds(dayKey, userId)
        if (eggId in used) return false
        return usedCount(dayKey, userId) < TimeExceptionPolicy.maximumDailyUsage
    }

    @Synchronized
    fun isUsed(eggId: String, dayKey: String, userId: String): Boolean =
        eggId in usedEggIds(dayKey, userId)

    @Synchronized
    fun usedCount(dayKey: String, userId: String): Int {
        val dayEntry = loadDayUsages().firstOrNull { it.userId == userId && it.dayKey == dayKey }
        val opIdsFromOps = loadOperations()
            .filter { it.userId == userId && it.dayKey == dayKey && it.status == TimeExceptionUsageStatus.COMMITTED }
            .map { it.operationId }
            .toSet()
        val opIdsFromDay = dayEntry?.committedOperationIds.orEmpty().toSet()
        val committedOpsCount = (opIdsFromOps + opIdsFromDay).size
        return if (committedOpsCount > 0) {
            committedOpsCount
        } else {
            usedEggIds(dayKey, userId).size
        }
    }

    @Synchronized
    fun remainingCount(dayKey: String, userId: String): Int =
        (TimeExceptionPolicy.maximumDailyUsage - usedCount(dayKey, userId)).coerceAtLeast(0)

    @Synchronized
    fun beginUsage(
        eggId: String,
        dayKey: String,
        userId: String,
        operationId: String,
        action: TimeExceptionAction,
        now: Instant = Instant.now(),
        eggIds: List<String> = emptyList(),
        dateKey: String? = null,
    ): Boolean {
        val resolvedIds = eggIds.ifEmpty { listOf(eggId) }
        if (!isUnlimited) {
            val usedEggs = usedEggIds(dayKey, userId)
            if (resolvedIds.any { it in usedEggs }) return false
            if (dateKey != null && dateKey in usedDateKeys(dayKey, userId)) return false
            if (usedCount(dayKey, userId) >= TimeExceptionPolicy.maximumDailyUsage) return false
        }
        val ops = loadOperations().toMutableList()
        if (ops.any { it.operationId == operationId }) return false
        if (!isUnlimited && ops.any { it.userId == userId && it.dayKey == dayKey && it.eggId == eggId && it.status == TimeExceptionUsageStatus.PENDING }) {
            return false
        }
        ops.add(
            TimeExceptionUsageOperation(
                operationId = operationId,
                userId = userId,
                dayKey = dayKey,
                eggId = eggId,
                eggIds = resolvedIds,
                dateKey = dateKey,
                action = action.name,
                status = TimeExceptionUsageStatus.PENDING,
                createdAtUtc = now.toString(),
            ),
        )
        saveOperations(ops)
        return true
    }

    @Synchronized
    fun commitUsage(operationId: String) {
        val ops = loadOperations().toMutableList()
        val idx = ops.indexOfFirst { it.operationId == operationId }
        if (idx < 0) return
        if (ops[idx].status == TimeExceptionUsageStatus.COMMITTED) return
        val committed = ops[idx].copy(status = TimeExceptionUsageStatus.COMMITTED)
        ops[idx] = committed
        saveOperations(ops)

        val idsToAdd = committed.eggIds.ifEmpty { listOf(committed.eggId) }
        val days = loadDayUsages().toMutableList()
        val dIdx = days.indexOfFirst { it.userId == committed.userId && it.dayKey == committed.dayKey }
        if (dIdx >= 0) {
            val existing = days[dIdx]
            val mergedIds = (existing.usedEggIds + idsToAdd).distinct()
            val mergedDates = if (committed.dateKey != null) {
                (existing.usedDateKeys + committed.dateKey).distinct()
            } else {
                existing.usedDateKeys
            }
            val mergedOps = (existing.committedOperationIds + committed.operationId).distinct()
            days[dIdx] = existing.copy(
                usedEggIds = mergedIds,
                usedDateKeys = mergedDates,
                committedOperationIds = mergedOps,
            )
        } else {
            days.add(
                TimeExceptionDayUsage(
                    userId = committed.userId,
                    dayKey = committed.dayKey,
                    usedEggIds = idsToAdd,
                    usedDateKeys = listOfNotNull(committed.dateKey),
                    committedOperationIds = listOf(committed.operationId),
                ),
            )
        }
        saveDayUsages(days)
        _revisionFlow.value += 1
    }

    private fun usedDateKeys(dayKey: String, userId: String): Set<String> {
        val dayEntry = loadDayUsages().firstOrNull { it.userId == userId && it.dayKey == dayKey }
        val committedDates = loadOperations()
            .filter { it.userId == userId && it.dayKey == dayKey && it.status == TimeExceptionUsageStatus.COMMITTED }
            .mapNotNull { it.dateKey }
        return (dayEntry?.usedDateKeys.orEmpty() + committedDates).toSet()
    }

    @Synchronized
    fun cancelUsage(operationId: String) {
        val ops = loadOperations().toMutableList()
        val idx = ops.indexOfFirst { it.operationId == operationId }
        if (idx < 0) return
        if (ops[idx].status == TimeExceptionUsageStatus.COMMITTED) return
        ops[idx] = ops[idx].copy(status = TimeExceptionUsageStatus.CANCELLED)
        saveOperations(ops)
    }

    private fun usedEggIds(dayKey: String, userId: String): Set<String> {
        val dayEntry = loadDayUsages().firstOrNull { it.userId == userId && it.dayKey == dayKey }
        val committedOps = loadOperations()
            .filter { it.userId == userId && it.dayKey == dayKey && it.status == TimeExceptionUsageStatus.COMMITTED }
            .flatMap { it.eggIds.ifEmpty { listOf(it.eggId) } }
        return (dayEntry?.usedEggIds.orEmpty() + committedOps).toSet()
    }

    private fun migrateLocalUsage(fromUserId: String, toUserId: String) {
        val days = loadDayUsages().toMutableList()
        val localDays = days.filter { it.userId == fromUserId }
        for (localDay in localDays) {
            val authIdx = days.indexOfFirst { it.userId == toUserId && it.dayKey == localDay.dayKey }
            if (authIdx >= 0) {
                val merged = (days[authIdx].usedEggIds + localDay.usedEggIds).distinct().sorted()
                days[authIdx] = days[authIdx].copy(usedEggIds = merged)
            } else {
                days.add(TimeExceptionDayUsage(userId = toUserId, dayKey = localDay.dayKey, usedEggIds = localDay.usedEggIds))
            }
        }
        days.removeAll { it.userId == fromUserId }
        saveDayUsages(days)

        val ops = loadOperations().map { op ->
            if (op.userId == fromUserId) op.copy(userId = toUserId) else op
        }
        saveOperations(ops)
    }

    private fun loadDayUsages(): List<TimeExceptionDayUsage> {
        val raw = prefs.getString(KEY_DAY_USAGE, null) ?: return emptyList()
        return runCatching { json.decodeFromString<List<TimeExceptionDayUsage>>(raw) }.getOrDefault(emptyList())
    }

    private fun saveDayUsages(items: List<TimeExceptionDayUsage>) {
        prefs.edit().putString(KEY_DAY_USAGE, json.encodeToString(items)).apply()
    }

    private fun loadOperations(): List<TimeExceptionUsageOperation> {
        val raw = prefs.getString(KEY_OPERATIONS, null) ?: return emptyList()
        return runCatching { json.decodeFromString<List<TimeExceptionUsageOperation>>(raw) }.getOrDefault(emptyList())
    }

    private fun saveOperations(items: List<TimeExceptionUsageOperation>) {
        prefs.edit().putString(KEY_OPERATIONS, json.encodeToString(items)).apply()
    }

    companion object {
        private val _revisionFlow = MutableStateFlow(0)
        val revisionFlow: StateFlow<Int> = _revisionFlow.asStateFlow()

        private const val KEY_DAY_USAGE = "time_exception_day_usage_v1"
        private const val KEY_OPERATIONS = "time_exception_operations_v1"
        private const val KEY_LOCAL_USER_ID = "time_exception_local_user_id_v1"
        private const val KEY_MIGRATED_PREFIX = "time_exception_migrated_local_user_v1"

        fun create(context: Context): TimeExceptionUsageStore {
            val prefs = context.getSharedPreferences("luminous_time_exception", Context.MODE_PRIVATE)
            return TimeExceptionUsageStore(prefs)
        }
    }
}
