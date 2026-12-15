package app.luminous.core.acrosstime

import app.luminous.core.storage.db.AcrossTimeWorkDao
import app.luminous.core.storage.db.AcrossTimeWorkEntity
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.time.LocalDate

class AcrossTimeCoordinator(
    private val dao: AcrossTimeWorkDao,
) {
    private val json = Json { ignoreUnknownKeys = true }

    suspend fun activePendingWork(todayKey: String, nowMillis: Long): AcrossTimeWork? {
        val all = dao.getAll().mapNotNull { decode(it) }
        val pending = all.firstOrNull { it.state.isPendingContinuation } ?: return null
        val updatedState = pending.effectiveState(todayKey)
        return if (updatedState != pending.state) {
            val updated = pending.copy(state = updatedState, updatedAtEpochMillis = nowMillis)
            save(updated)
            updated
        } else {
            pending
        }
    }

    suspend fun allWorks(): List<AcrossTimeWork> =
        dao.getAll().mapNotNull(::decode)

    suspend fun workForId(workId: String): AcrossTimeWork? =
        dao.getByWorkId(workId)?.let { decode(it) }

    suspend fun workForDayKey(dayKey: String): AcrossTimeWork? =
        dao.getByDayKey(dayKey)?.let { decode(it) }

    suspend fun save(work: AcrossTimeWork) {
        val entity = AcrossTimeWorkEntity(
            workId = work.workID,
            formatRaw = work.format.id,
            stateRaw = work.state.id,
            firstDayKey = work.firstCaptureDate,
            secondDayKey = work.secondCaptureDate,
            updatedAtEpochMillis = work.updatedAtEpochMillis,
            payloadJson = json.encodeToString(work),
        )
        dao.upsert(entity)
    }

    suspend fun finalizeAsSingle(workId: String, nowMillis: Long): AcrossTimeWork? {
        val work = workForId(workId) ?: return null
        if (work.secondCapture != null) return null
        if (work.state != AcrossTimeWorkState.WAITING_FOR_SECOND &&
            work.state != AcrossTimeWorkState.READY_FOR_SECOND &&
            work.state != AcrossTimeWorkState.RECOVERABLE_ERROR
        ) {
            return null
        }
        val finalized = work.copy(
            state = AcrossTimeWorkState.FINALIZED_AS_SINGLE,
            updatedAtEpochMillis = nowMillis,
        )
        save(finalized)
        return finalized
    }

    suspend fun handleDayReset(dayKey: String, nowMillis: Long) {
        val work = workForDayKey(dayKey) ?: return
        if (work.firstCaptureDate == dayKey && work.secondCapture == null) {
            dao.deleteByWorkId(work.workID)
        } else if (work.secondCaptureDate == dayKey) {
            val reverted = work.copy(
                secondCapture = null,
                secondCaptureDate = null,
                finalImageName = null,
                finalThumbnailName = null,
                finalRevealAtEpochMillis = null,
                finalDevelopmentSnapshot = null,
                recoveryStage = null,
                state = AcrossTimeWorkState.READY_FOR_SECOND,
                updatedAtEpochMillis = nowMillis,
            )
            save(reverted)
        }
    }

    private fun decode(entity: AcrossTimeWorkEntity): AcrossTimeWork? =
        runCatching { json.decodeFromString<AcrossTimeWork>(entity.payloadJson) }.getOrNull()

    companion object {
        fun nextDayKey(afterDayKey: String): String = runCatching {
            LocalDate.parse(afterDayKey).plusDays(1).toString()
        }.getOrDefault(afterDayKey)
    }
}
