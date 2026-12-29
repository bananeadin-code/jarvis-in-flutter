package com.bananeadincode.jarvis_in_flutter

import android.app.Notification
import android.app.Person
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.os.Parcelable
import android.os.SystemClock
import android.service.notification.StatusBarNotification
import android.speech.tts.TextToSpeech
import java.util.Locale

class Announcer(context: Context) : TextToSpeech.OnInitListener {
    private val app = context.applicationContext
    private val audio = app.getSystemService(AudioManager::class.java)
    private val speech = TextToSpeech(app, this)
    private var ready = false
    private val waiting = mutableListOf<String>()
    private val spoken = ArrayDeque<String>()
    private var lastCallKey: String? = null
    private var lastCallAt = 0L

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
            waiting.forEach(::speak)
        }
        waiting.clear()
    }

    fun say(phrase: String) {
        if (ready) speak(phrase) else waiting += phrase
    }

    fun onPosted(notification: StatusBarNotification, driving: Boolean) {
        val content = notification.notification
        if (isIncomingCall(content)) {
            if (driving || privateAudio()) {
                announceCall(notification)
            }
            return
        }
        if (driving && isMessage(notification)) {
            announceMessage(notification)
        }
    }

    fun privateAudio(): Boolean {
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

    fun shutdown() {
        speech.shutdown()
    }

    private fun speak(phrase: String) {
        speech.speak(phrase, TextToSpeech.QUEUE_ADD, null, phrase.hashCode().toString())
    }

    private fun announceCall(notification: StatusBarNotification) {
        val now = SystemClock.elapsedRealtime()
        if (notification.key == lastCallKey && now - lastCallAt < REPEAT_WINDOW_MS) {
            return
        }
        lastCallKey = notification.key
        lastCallAt = now
        val caller = notification.notification.extras
            .getCharSequence(Notification.EXTRA_TITLE)
            ?.toString()
            ?.takeIf { it.isNotBlank() }
            ?: "un número desconocido"
        say("Te llama $caller")
    }

    private fun announceMessage(notification: StatusBarNotification) {
        val extras = notification.notification.extras
        val last = lastMessage(extras)
        val text = (last?.first ?: extras.getCharSequence(Notification.EXTRA_TEXT)?.toString())
            ?.trim()
            ?.takeIf { it.isNotEmpty() }
            ?: return
        if (last != null && last.second == null) {
            return
        }
        val signature = "${notification.key}|$text"
        if (signature in spoken) {
            return
        }
        spoken.addLast(signature)
        while (spoken.size > MAX_REMEMBERED) {
            spoken.removeFirst()
        }
        val sender = last?.second
            ?: extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()
            ?: "alguien"
        val appName = runCatching {
            val manager = app.packageManager
            manager.getApplicationLabel(
                manager.getApplicationInfo(notification.packageName, 0),
            ).toString()
        }.getOrDefault("")
        val where = if (appName.isEmpty()) "" else " en $appName"
        say("Mensaje de $sender$where: ${text.take(MAX_TEXT)}")
    }

    private fun isMessage(notification: StatusBarNotification): Boolean {
        val content = notification.notification
        if (notification.packageName == app.packageName || notification.isOngoing) {
            return false
        }
        if (content.flags and Notification.FLAG_GROUP_SUMMARY != 0) {
            return false
        }
        return content.category == Notification.CATEGORY_MESSAGE ||
            content.extras.containsKey(Notification.EXTRA_MESSAGES)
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

    private fun lastMessage(extras: Bundle): Pair<String, String?>? {
        val values = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            extras.getParcelableArray(Notification.EXTRA_MESSAGES, Parcelable::class.java)
        } else {
            @Suppress("DEPRECATION")
            extras.getParcelableArray(Notification.EXTRA_MESSAGES)
        }
        val message = values?.lastOrNull() as? Bundle ?: return null
        val text = message.getCharSequence("text")?.toString() ?: return null
        return text to senderOf(message)
    }

    private fun senderOf(message: Bundle): String? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val person = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                message.getParcelable("sender_person", Person::class.java)
            } else {
                @Suppress("DEPRECATION")
                message.getParcelable("sender_person")
            }
            person?.name?.let { return it.toString() }
        }
        return message.getCharSequence("sender")?.toString()
    }

    companion object {
        private const val REPEAT_WINDOW_MS = 60_000L
        private const val MAX_REMEMBERED = 50
        private const val MAX_TEXT = 200
    }
}
