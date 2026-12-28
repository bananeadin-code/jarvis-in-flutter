package com.bananeadincode.jarvis_in_flutter

import android.app.Notification
import android.app.Person
import android.app.RemoteInput
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaMetadata
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.os.Build
import android.os.Bundle
import android.os.Parcelable
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

class NotificationsController(private val context: Context) : NotificationsHostApi {
    private val component = ComponentName(context, JarvisNotificationListener::class.java)

    override fun hasAccess(): Boolean {
        val enabled = Settings.Secure.getString(
            context.contentResolver,
            "enabled_notification_listeners",
        ) ?: return false
        return enabled.split(':')
            .mapNotNull { ComponentName.unflattenFromString(it) }
            .any { it == component }
    }

    override fun openAccessSettings() {
        context.startActivity(
            Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    override fun active(): List<DeviceNotification> {
        val listener = JarvisNotificationListener.instance
        if (listener == null) {
            if (hasAccess()) {
                NotificationListenerService.requestRebind(component)
            }
            return emptyList()
        }
        return listener.activeNotifications.orEmpty()
            .filter(::isUserFacing)
            .sortedByDescending { it.postTime }
            .map(::toDeviceNotification)
    }

    override fun nowPlaying(): NowPlaying? {
        if (!hasAccess()) {
            return null
        }
        val sessions = context.getSystemService(MediaSessionManager::class.java)
            .getActiveSessions(component)
        val session = sessions.firstOrNull {
            it.playbackState?.state == PlaybackState.STATE_PLAYING
        } ?: sessions.firstOrNull() ?: return null
        val metadata = session.metadata
        return NowPlaying(
            packageName = session.packageName,
            appName = appName(session.packageName),
            playing = session.playbackState?.state == PlaybackState.STATE_PLAYING,
            title = metadata?.getString(MediaMetadata.METADATA_KEY_TITLE),
            artist = metadata?.getString(MediaMetadata.METADATA_KEY_ARTIST),
            album = metadata?.getString(MediaMetadata.METADATA_KEY_ALBUM),
        )
    }

    private fun isUserFacing(notification: StatusBarNotification): Boolean =
        notification.isClearable &&
            notification.packageName != context.packageName &&
            notification.notification.flags and Notification.FLAG_GROUP_SUMMARY == 0

    private fun toDeviceNotification(notification: StatusBarNotification): DeviceNotification {
        val extras = notification.notification.extras
        val lines = extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)
            ?.joinToString("\n")
        val text = lines
            ?: extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
            ?: extras.getCharSequence(Notification.EXTRA_TEXT)
        return DeviceNotification(
            key = notification.key,
            packageName = notification.packageName,
            appName = appName(notification.packageName),
            postedAt = notification.postTime,
            canReply = replyAction(notification) != null,
            messages = messagesOf(extras),
            title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString(),
            text = text?.toString(),
            conversation = extras.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE)
                ?.toString(),
        )
    }

    private fun messagesOf(extras: Bundle): List<NotificationMessage> =
        parcelablesOf(extras, Notification.EXTRA_MESSAGES)
            .filterIsInstance<Bundle>()
            .mapNotNull { message ->
                val text = message.getCharSequence(KEY_TEXT)?.toString()
                    ?: return@mapNotNull null
                NotificationMessage(
                    text = text,
                    time = message.getLong(KEY_TIME),
                    sender = senderOf(message),
                )
            }
            .takeLast(MAX_MESSAGES)

    private fun parcelablesOf(extras: Bundle, key: String): List<Parcelable> {
        val values = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            extras.getParcelableArray(key, Parcelable::class.java)
        } else {
            @Suppress("DEPRECATION")
            extras.getParcelableArray(key)
        }
        return values?.toList().orEmpty()
    }

    private fun senderOf(message: Bundle): String? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val person = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                message.getParcelable(KEY_SENDER_PERSON, Person::class.java)
            } else {
                @Suppress("DEPRECATION")
                message.getParcelable(KEY_SENDER_PERSON)
            }
            person?.name?.let { return it.toString() }
        }
        return message.getCharSequence(KEY_SENDER)?.toString()
    }

    override fun reply(key: String, text: String) {
        val notification = JarvisNotificationListener.instance
            ?.activeNotifications
            ?.firstOrNull { it.key == key }
            ?: throw NotificationsFlutterError("not_found", "La notificación ya no existe.")
        val action = replyAction(notification)
            ?: throw NotificationsFlutterError("no_reply", "Esa notificación no admite respuesta.")
        val inputs = action.remoteInputs.filter { it.allowFreeFormInput }.toTypedArray()
        val results = Bundle().apply {
            inputs.forEach { putCharSequence(it.resultKey, text) }
        }
        val intent = Intent().addFlags(Intent.FLAG_RECEIVER_FOREGROUND)
        RemoteInput.addResultsToIntent(inputs, intent, results)
        action.actionIntent.send(context, 0, intent)
    }

    private fun replyAction(notification: StatusBarNotification): Notification.Action? =
        notification.notification.actions?.firstOrNull { action ->
            action.remoteInputs?.any { it.allowFreeFormInput } == true
        }

    private fun appName(packageName: String): String = try {
        val manager = context.packageManager
        manager.getApplicationLabel(manager.getApplicationInfo(packageName, 0)).toString()
    } catch (error: PackageManager.NameNotFoundException) {
        packageName
    }

    companion object {
        private const val KEY_TEXT = "text"
        private const val KEY_TIME = "time"
        private const val KEY_SENDER = "sender"
        private const val KEY_SENDER_PERSON = "sender_person"
        private const val MAX_MESSAGES = 25
    }
}
