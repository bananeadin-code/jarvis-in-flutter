package com.bananeadincode.jarvis_in_flutter

import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

class JarvisNotificationListener : NotificationListenerService() {
    private var announcer: Announcer? = null
    private val devices = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>?) {
            DrivingMode.update(this@JarvisNotificationListener)
        }

        override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>?) {
            DrivingMode.update(this@JarvisNotificationListener)
        }
    }

    override fun onListenerConnected() {
        instance = this
        if (announcer == null) {
            announcer = Announcer(this)
            getSystemService(AudioManager::class.java)
                .registerAudioDeviceCallback(devices, Handler(Looper.getMainLooper()))
        }
        DrivingMode.update(this)
    }

    override fun onListenerDisconnected() {
        if (instance === this) {
            instance = null
        }
    }

    override fun onNotificationPosted(notification: StatusBarNotification) {
        announcer?.onPosted(notification, DrivingMode.isActive(this))
    }

    fun say(phrase: String) {
        announcer?.say(phrase)
    }

    fun privateAudio(): Boolean = announcer?.privateAudio() ?: false

    override fun onDestroy() {
        if (instance === this) {
            instance = null
        }
        if (announcer != null) {
            getSystemService(AudioManager::class.java).unregisterAudioDeviceCallback(devices)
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
