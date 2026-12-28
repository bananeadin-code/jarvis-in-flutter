package com.bananeadincode.jarvis_in_flutter

import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

class JarvisNotificationListener : NotificationListenerService() {
    private var announcer: CallAnnouncer? = null

    override fun onListenerConnected() {
        instance = this
        if (announcer == null) {
            announcer = CallAnnouncer(this)
        }
    }

    override fun onListenerDisconnected() {
        if (instance === this) {
            instance = null
        }
    }

    override fun onNotificationPosted(notification: StatusBarNotification) {
        announcer?.onPosted(notification)
    }

    override fun onDestroy() {
        if (instance === this) {
            instance = null
        }
        announcer?.shutdown()
        announcer = null
        super.onDestroy()
    }

    companion object {
        @Volatile
        var instance: JarvisNotificationListener? = null
            private set
    }
}
