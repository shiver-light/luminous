package app.luminous.app

import android.app.Application
import app.luminous.core.together.PushNotificationManager

class LuminousApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        PushNotificationManager.initIfConsented(this)
    }
}
