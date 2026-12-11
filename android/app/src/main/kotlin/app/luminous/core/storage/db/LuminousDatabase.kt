package app.luminous.core.storage.db

import android.content.Context
import androidx.room.Database
import androidx.room.Room
import androidx.room.RoomDatabase

@Database(
    entities = [
        ShutterRecordEntity::class,
        DailyPromptEntity::class,
        ArtworkEntity::class,
    ],
    version = 1,
    exportSchema = false,
)
abstract class LuminousDatabase : RoomDatabase() {
    abstract fun shutterDao(): ShutterDao
    abstract fun dailyPromptDao(): DailyPromptDao
    abstract fun artworkDao(): ArtworkDao

    companion object {
        @Volatile
        private var instance: LuminousDatabase? = null

        fun getInstance(context: Context): LuminousDatabase =
            instance ?: synchronized(this) {
                instance ?: Room.databaseBuilder(
                    context.applicationContext,
                    LuminousDatabase::class.java,
                    "luminous.db",
                ).build().also { instance = it }
            }
    }
}
