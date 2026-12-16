package app.luminous.core.storage.db

import androidx.room.Dao
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import androidx.room.Update
import kotlinx.coroutines.flow.Flow

@Dao
interface ShutterDao {
    @Query("SELECT * FROM shutter_records WHERE dayKey = :dayKey LIMIT 1")
    suspend fun getByDayKey(dayKey: String): ShutterRecordEntity?

    @Query("SELECT * FROM shutter_records ORDER BY dayKey DESC")
    suspend fun getAll(): List<ShutterRecordEntity>

    @Query("SELECT * FROM shutter_records ORDER BY dayKey DESC")
    fun observeAll(): Flow<List<ShutterRecordEntity>>

    @Insert(onConflict = OnConflictStrategy.ABORT)
    suspend fun insert(record: ShutterRecordEntity)

    @Update
    suspend fun update(record: ShutterRecordEntity)

    @Query("UPDATE shutter_records SET stateRaw = :stateRaw, lastError = :lastError WHERE dayKey = :dayKey")
    suspend fun updateState(dayKey: String, stateRaw: String, lastError: String? = null)

    @Query("DELETE FROM shutter_records WHERE dayKey = :dayKey")
    suspend fun deleteByDayKey(dayKey: String)
}

@Dao
interface DailyPromptDao {
    @Query("SELECT * FROM daily_prompts WHERE dayKey = :dayKey LIMIT 1")
    suspend fun getByDayKey(dayKey: String): DailyPromptEntity?

    @Query("SELECT * FROM daily_prompts ORDER BY dayKey DESC LIMIT :limit")
    suspend fun getRecent(limit: Int): List<DailyPromptEntity>

    @Insert(onConflict = OnConflictStrategy.ABORT)
    suspend fun insert(entity: DailyPromptEntity)

    @Update
    suspend fun update(entity: DailyPromptEntity)

    @Query("DELETE FROM daily_prompts WHERE dayKey = :dayKey")
    suspend fun deleteByDayKey(dayKey: String)
}

@Dao
interface ArtworkDao {
    @Query("SELECT * FROM artworks WHERE dayKey = :dayKey LIMIT 1")
    suspend fun getByDayKey(dayKey: String): ArtworkEntity?

    @Query("SELECT * FROM artworks WHERE deletedAtEpochMillis IS NULL ORDER BY dayKey DESC")
    fun observeActive(): Flow<List<ArtworkEntity>>

    @Query("SELECT * FROM artworks WHERE deletedAtEpochMillis IS NULL ORDER BY dayKey DESC")
    suspend fun getAllActive(): List<ArtworkEntity>

    @Query("SELECT * FROM artworks WHERE deletedAtEpochMillis IS NULL AND dayKey BETWEEN :startDayKey AND :endDayKey ORDER BY dayKey ASC")
    suspend fun getActiveInRange(startDayKey: String, endDayKey: String): List<ArtworkEntity>

    @Insert(onConflict = OnConflictStrategy.ABORT)
    suspend fun insert(entity: ArtworkEntity)

    @Query("UPDATE artworks SET deletedAtEpochMillis = :deletedAtEpochMillis WHERE dayKey = :dayKey")
    suspend fun markDeleted(dayKey: String, deletedAtEpochMillis: Long)

    @Query("UPDATE artworks SET adjustmentsJson = :adjustmentsJson WHERE dayKey = :dayKey")
    suspend fun updateAdjustments(dayKey: String, adjustmentsJson: String)

    @Query("UPDATE artworks SET chromaJson = :chromaJson WHERE dayKey = :dayKey")
    suspend fun updateChromaJson(dayKey: String, chromaJson: String?)

    @Query("UPDATE artworks SET originalName = :originalName, thumbnailName = :thumbnailName WHERE dayKey = :dayKey")
    suspend fun updatePhotoFiles(dayKey: String, originalName: String, thumbnailName: String)

    @Query("SELECT MAX(archiveNumber) FROM artworks")
    suspend fun maxArchiveNumber(): Int?

    @Query("DELETE FROM artworks WHERE dayKey = :dayKey")
    suspend fun deleteByDayKey(dayKey: String)
}

@Dao
interface AcrossTimeWorkDao {
    @Query("SELECT * FROM across_time_works ORDER BY updatedAtEpochMillis DESC")
    suspend fun getAll(): List<AcrossTimeWorkEntity>

    @Query("SELECT * FROM across_time_works WHERE workId = :workId LIMIT 1")
    suspend fun getByWorkId(workId: String): AcrossTimeWorkEntity?

    @Query("SELECT * FROM across_time_works WHERE firstDayKey = :dayKey OR secondDayKey = :dayKey LIMIT 1")
    suspend fun getByDayKey(dayKey: String): AcrossTimeWorkEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(entity: AcrossTimeWorkEntity)

    @Query("DELETE FROM across_time_works WHERE workId = :workId")
    suspend fun deleteByWorkId(workId: String)
}
