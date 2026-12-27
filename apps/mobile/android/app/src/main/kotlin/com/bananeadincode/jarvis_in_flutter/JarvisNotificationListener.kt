package com.bananeadincode.jarvis_in_flutter

import android.service.notification.NotificationListenerService

class JarvisNotificationListener : NotificationListenerService() {
    override fun onListenerConnected() {
        instance = this
    }

    override fun onListenerDisconnected() {
        if (instance === this) {
            instance = null
        }
    }

    override fun onDestroy() {
        if (instance === this) {
            instance = null
        }
        super.onDestroy()
    }

    companion object {
        @Volatile
        var instance: JarvisNotificationListener? = null
            private set
    }
}