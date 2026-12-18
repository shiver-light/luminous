package app.luminous.core.together

import android.content.Context
import android.content.Intent
import app.luminous.app.MainActivity
import cn.jpush.android.api.CustomMessage
import cn.jpush.android.api.NotificationMessage
import cn.jpush.android.service.JCommonService
import cn.jpush.android.service.JPushMessageReceiver

class LuminousJPushService : JCommonService()

class LuminousJPushReceiver : JPushMessageReceiver() {
    override fun onRegister(context: Context, registrationId: String) {
        PushNotificationManager.onRegistrationIdReceived(context, registrationId)
    }

    override fun onNotifyMessageArrived(context: Context, message: NotificationMessage) {
        PushNotificationManager.handleMessageArrived(
            context = context,
            notificationId = message.notificationId,
            extrasJson = message.notificationExtras,
        )
    }

    override fun onNotifyMessageOpened(context: Context, message: NotificationMessage) {
        PushNotificationManager.handleNotificationOpened(context, message.notificationExtras)
        val launchIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(PushNotificationManager.EXTRA_PUSH_EXTRAS, message.notificationExtras)
        }
        context.startActivity(launchIntent)
    }

    override fun onMessage(context: Context, customMessage: CustomMessage) {
        PushNotificationManager.handleMessageArrived(
            context = context,
            notificationId = 0,
            extrasJson = customMessage.extra,
        )
    }

    override fun onNotificationSettingsCheck(context: Context, isOn: Boolean, source: Int) {
        PushNotificationManager.refreshPermissionStatus(context)
    }
}
