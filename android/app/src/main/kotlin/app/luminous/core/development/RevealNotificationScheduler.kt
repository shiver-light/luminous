package app.luminous.core.development

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import java.time.Duration
import java.time.Instant
import java.util.concurrent.TimeUnit

class RevealNotificationWorker(
    appContext: Context,
    params: WorkerParameters,
) : CoroutineWorker(appContext, params) {

    override suspend fun doWork(): Result {
        val dayKey = inputData.getString(KEY_DAY_KEY) ?: return Result.success()
        ensureChannel(applicationContext)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(applicationContext, Manifest.permission.POST_NOTIFICATIONS)
            != PackageManager.PERMISSION_GRANTED
        ) {
            return Result.success()
        }

        val notification = NotificationCompat.Builder(applicationContext, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_menu_camera)
            .setContentTitle("今日光影已显影")
            .setContentText("你在 $dayKey 拍下的瞬间已经可以查看。")
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setAutoCancel(true)
            .build()

        NotificationManagerCompat.from(applicationContext).notify(dayKey.hashCode(), notification)
        return Result.success()
    }

    companion object {
        const val CHANNEL_ID = "luminous_reveal"
        const val KEY_DAY_KEY = "day_key"

        fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "作品显影提醒",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ).apply {
                    description = "延迟显影完成后提醒查看今日作品"
                }
                manager.createNotificationChannel(channel)
            }
        }
    }
}

class RevealNotificationScheduler(private val context: Context) {
    fun schedule(dayKey: String, revealAt: Instant, now: Instant = Instant.now()) {
        val delayMillis = Duration.between(now, revealAt).toMillis().coerceAtLeast(0L)
        val request = OneTimeWorkRequestBuilder<RevealNotificationWorker>()
            .setInitialDelay(delayMillis, TimeUnit.MILLISECONDS)
            .setInputData(workDataOf(RevealNotificationWorker.KEY_DAY_KEY to dayKey))
            .build()

        WorkManager.getInstance(context).enqueueUniqueWork(
            "reveal_$dayKey",
            ExistingWorkPolicy.REPLACE,
            request,
        )
    }
}
