package app.luminous.core.storage.db

import android.content.Context
import androidx.room.Database
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase

@Database(
    entities = [
        ShutterRecordEntity::class,
        DailyPromptEntity::class,
        ArtworkEntity::class,
        AcrossTimeWorkEntity::class,
    ],
    version = 4,
    exportSchema = false,
)
abstract class LuminousDatabase : RoomDatabase() {
    abstract fun shutterDao(): ShutterDao
    abstract fun dailyPromptDao(): DailyPromptDao
    abstract fun artworkDao(): ArtworkDao
    abstract fun acrossTimeWorkDao(): AcrossTimeWorkDao

    companion object {
        @Volatile
        private var instance: LuminousDatabase? = null

        val MIGRATION_1_2 = object : Migration(1, 2) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE artworks ADD COLUMN workId TEXT")
                db.execSQL("ALTER TABLE artworks ADD COLUMN frameIndex INTEGER")
                db.execSQL(
                    """
                    CREATE TABLE IF NOT EXISTS across_time_works (
                        workId TEXT NOT NULL PRIMARY KEY,
                        formatRaw TEXT NOT NULL,
                        stateRaw TEXT NOT NULL,
                        firstDayKey TEXT NOT NULL,
                        secondDayKey TEXT,
                        updatedAtEpochMillis INTEGER NOT NULL,
                        payloadJson TEXT NOT NULL
                    )
                    """.trimIndent(),
                )
            }
        }

        val MIGRATION_2_3 = object : Migration(2, 3) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE artworks ADD COLUMN chromaJson TEXT")
            }
        }

        val MIGRATION_3_4 = object : Migration(3, 4) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE artworks ADD COLUMN captureContextJson TEXT")
            }
        }

        fun getInstance(context: Context): LuminousDatabase =
            instance ?: synchronized(this) {
                instance ?: Room.databaseBuilder(
                    context.applicationContext,
                    LuminousDatabase::class.java,
                    "luminous.db",
                )
                    .addMigrations(MIGRATION_1_2, MIGRATION_2_3, MIGRATION_3_4)
                    .build()
                    .also { instance = it }
            }
    }
}
