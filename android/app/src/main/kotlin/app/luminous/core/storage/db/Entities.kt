package app.luminous.core.storage.db

import androidx.room.Entity
import androidx.room.PrimaryKey

@Entity(tableName = "shutter_records")
data class ShutterRecordEntity(
    @PrimaryKey val dayKey: String,
    val stateRaw: String,
    val captureToken: String,
    val consumedAtEpochMillis: Long,
    val timeZoneId: String,
    val lastError: String? = null,
)

@Entity(tableName = "daily_prompts")
data class DailyPromptEntity(
    @PrimaryKey val dayKey: String,
    val promptId: String,
    val title: String,
    val hint: String,
    val modeRaw: String,
    val selectedThemeJson: String? = null,
    val candidatesJson: String? = null,
    val createdAtEpochMillis: Long,
    val confirmedAtEpochMillis: Long? = null,
)

@Entity(tableName = "artworks")
data class ArtworkEntity(
    @PrimaryKey val dayKey: String,
    val originalName: String,
    val thumbnailName: String,
    val capturedAtEpochMillis: Long,
    val revealAtEpochMillis: Long,
    val deletedAtEpochMillis: Long? = null,
    val filmPresetId: String,
    val paperTemplateId: String,
    val renderSeed: Long,
    val adjustmentsJson: String? = null,
    val archiveNumber: Int? = null,
    val momentJson: String? = null,
    val workId: String? = null,
    val frameIndex: Int? = null,
    val chromaJson: String? = null,
    val captureContextJson: String? = null,
)

@Entity(tableName = "across_time_works")
data class AcrossTimeWorkEntity(
    @PrimaryKey val workId: String,
    val formatRaw: String,
    val stateRaw: String,
    val firstDayKey: String,
    val secondDayKey: String? = null,
    val updatedAtEpochMillis: Long,
    val payloadJson: String,
)
