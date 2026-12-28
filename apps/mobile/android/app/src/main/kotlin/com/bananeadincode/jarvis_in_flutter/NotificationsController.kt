package com.bananeadincode.jarvis_in_flutter

import android.app.Notification
import android.app.RemoteInput
import android.os.Bundle
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaMetadata
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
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
            title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString(),
            text = text?.toString(),
        )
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
}