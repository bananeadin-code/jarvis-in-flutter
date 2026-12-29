package com.bananeadincode.jarvis_in_flutter

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

object ReminderStore {
    private const val PREFERENCES = "jarvis_reminders"
    private const val ITEMS = "items"

    fun all(context: Context): List<Reminder> {
        val raw = preferences(context).getString(ITEMS, null) ?: return emptyList()
        val array = runCatching { JSONArray(raw) }.getOrNull() ?: return emptyList()
        return List(array.length()) { index ->
            val item = array.getJSONObject(index)
            Reminder(item.getString("id"), item.getString("message"), item.getLong("at"))
        }
    }

    fun add(context: Context, reminder: Reminder) {
        save(context, all(context) + reminder)
    }

    fun remove(context: Context, id: String): Reminder? {
        val current = all(context)
        val found = current.firstOrNull { it.id == id } ?: return null
        save(context, current - found)
        return found
    }

    private fun save(context: Context, reminders: List<Reminder>) {
        val array = JSONArray()
        reminders.forEach {
            array.put(JSONObject().put("id", it.id).put("message", it.message).put("at", it.at))
        }
        preferences(context).edit().putString(ITEMS, array.toString()).apply()
    }

    private fun preferences(context: Context) =
        context.applicationContext.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
}

object ReminderScheduler {
    private const val EXTRA_ID = "reminder_id"

    fun schedule(context: Context, reminder: Reminder) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val intent = pendingIntent(context, reminder.id)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()) {
            alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, reminder.at, intent)
        } else {
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, reminder.at, intent)
        }
    }

    fun cancel(context: Context, id: String) {
        context.getSystemService(AlarmManager::class.java).cancel(pendingIntent(context, id))
    }

    fun idOf(intent: Intent): String? = intent.getStringExtra(EXTRA_ID)

    private fun pendingIntent(context: Context, id: String): PendingIntent = PendingIntent.getBroadcast(
        context,
        id.hashCode(),
        Intent(context, ReminderReceiver::class.java).putExtra(EXTRA_ID, id),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )
}

object ReminderNotifier {
    private const val CHANNEL = "reminders"

    fun show(context: Context, reminder: Reminder) {
        post(context, reminder)
        val listener = JarvisNotificationListener.instance ?: return
        if (DrivingMode.isActive(context) || listener.privateAudio()) {
            listener.say("Recordatorio: ${reminder.message}")
        }
    }

    private fun post(context: Context, reminder: Reminder) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        val manager = context.getSystemService(NotificationManager::class.java)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "Recordatorios", NotificationManager.IMPORTANCE_HIGH),
            )
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        val open = context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
            PendingIntent.getActivity(context, 0, it, PendingIntent.FLAG_IMMUTABLE)
        }
        val notification = builder
            .setSmallIcon(android.R.drawable.ic_popup_reminder)
            .setContentTitle("Recordatorio")
            .setContentText(reminder.message)
            .setStyle(Notification.BigTextStyle().bigText(reminder.message))
            .setAutoCancel(true)
            .setContentIntent(open)
            .build()
        manager.notify(reminder.id.hashCode(), notification)
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = ReminderScheduler.idOf(intent) ?: return
        val reminder = ReminderStore.remove(context, id) ?: return
        ReminderNotifier.show(context, reminder)
    }
}

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED &&
            intent.action != Intent.ACTION_MY_PACKAGE_REPLACED
        ) {
            return
        }
        val now = System.currentTimeMillis()
        ReminderStore.all(context).forEach { reminder ->
            if (reminder.at <= now) {
                ReminderStore.remove(context, reminder.id)
                ReminderNotifier.show(context, reminder)
            } else {
                ReminderScheduler.schedule(context, reminder)
            }
        }
    }
}
