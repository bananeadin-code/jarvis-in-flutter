package com.bananeadincode.jarvis_in_flutter

import android.app.Notification
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.SystemClock
import android.service.notification.StatusBarNotification
import android.speech.tts.TextToSpeech
import java.util.Locale

class CallAnnouncer(context: Context) : TextToSpeech.OnInitListener {
    private val audio = context.getSystemService(AudioManager::class.java)
    private val speech = TextToSpeech(context.applicationContext, this)
    private var ready = false
    private var waiting: String? = null
    private var lastKey: String? = null
    private var lastAt = 0L

    override fun onInit(status: Int) {
        ready = status == TextToSpeech.SUCCESS
        if (ready) {
            speech.language = Locale.getDefault()
            speech.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANT)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build(),
            )
            waiting?.let(::speak)
        }
        waiting = null
    }

    fun onPosted(notification: StatusBarNotification) {
        if (!isIncomingCall(notification.notification) || !privateAudio()) {
            return
        }
        val now = SystemClock.elapsedRealtime()
        if (notification.key == lastKey && now - lastAt < REPEAT_WINDOW_MS) {
            return
        }
        lastKey = notification.key
        lastAt = now
        val caller = notification.notification.extras
            .getCharSequence(Notification.EXTRA_TITLE)
            ?.toString()
            ?.takeIf { it.isNotBlank() }
            ?: "un número desconocido"
        val phrase = "Te llama $caller"
        if (ready) speak(phrase) else waiting = phrase
    }

    fun shutdown() {
        speech.shutdown()
    }

    private fun speak(phrase: String) {
        speech.speak(phrase, TextToSpeech.QUEUE_FLUSH, null, "call")
    }

    private fun isIncomingCall(notification: Notification): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            notification.extras.containsKey(Notification.EXTRA_CALL_TYPE)
        ) {
            return notification.extras.getInt(Notification.EXTRA_CALL_TYPE) ==
                Notification.CallStyle.CALL_TYPE_INCOMING
        }
        return notification.category == Notification.CATEGORY_CALL &&
            notification.fullScreenIntent != null
    }

    private fun privateAudio(): Boolean {
        val types = mutableSetOf(
            AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
            AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
            AudioDeviceInfo.TYPE_WIRED_HEADSET,
            AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
            AudioDeviceInfo.TYPE_USB_HEADSET,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            types += AudioDeviceInfo.TYPE_BLE_HEADSET
            types += AudioDeviceInfo.TYPE_BLE_SPEAKER
        }
        return audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS).any { it.type in types }
    }

    companion object {
        private const val REPEAT_WINDOW_MS = 60_000L
    }
}
