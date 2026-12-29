package com.bananeadincode.jarvis_in_flutter

import android.Manifest
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.provider.CalendarContract
import java.util.TimeZone
import java.util.UUID

class AssistController(private val context: Context) : AssistHostApi {
    override fun drivingState(): DrivingState = DrivingMode.state(context)

    override fun setDriving(active: Boolean): DrivingState {
        DrivingMode.set(context, active)
        return DrivingMode.state(context)
    }

    override fun rememberCurrentCar(): String? = DrivingMode.rememberCurrentCar(context)

    override fun forgetCar() {
        DrivingMode.forgetCar(context)
    }

    override fun hasCalendarAccess(): Boolean =
        granted(Manifest.permission.READ_CALENDAR) && granted(Manifest.permission.WRITE_CALENDAR)

    override fun hasNotificationPermission(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            granted(Manifest.permission.POST_NOTIFICATIONS)

    override fun addReminder(message: String, at: Long): Reminder {
        val reminder = Reminder(UUID.randomUUID().toString().take(8), message, at)
        ReminderStore.add(context, reminder)
        ReminderScheduler.schedule(context, reminder)
        return reminder
    }

    override fun reminders(): List<Reminder> = ReminderStore.all(context).sortedBy { it.at }

    override fun cancelReminder(id: String): Boolean {
        ReminderScheduler.cancel(context, id)
        return ReminderStore.remove(context, id) != null
    }

    override fun events(from: Long, to: Long): List<CalendarEvent> {
        requireCalendar()
        val uri = CalendarContract.Instances.CONTENT_URI.buildUpon().also {
            ContentUris.appendId(it, from)
            ContentUris.appendId(it, to)
        }.build()
        val projection = arrayOf(
            CalendarContract.Instances.TITLE,
            CalendarContract.Instances.BEGIN,
            CalendarContract.Instances.END,
            CalendarContract.Instances.ALL_DAY,
            CalendarContract.Instances.EVENT_LOCATION,
            CalendarContract.Instances.CALENDAR_DISPLAY_NAME,
        )
        val found = mutableListOf<CalendarEvent>()
        context.contentResolver.query(
            uri,
            projection,
            "${CalendarContract.Instances.VISIBLE} = 1",
            null,
            "${CalendarContract.Instances.BEGIN} ASC",
        )?.use { cursor ->
            while (cursor.moveToNext() && found.size < MAX_EVENTS) {
                found += CalendarEvent(
                    title = cursor.getString(0) ?: "Sin título",
                    start = cursor.getLong(1),
                    end = cursor.getLong(2),
                    allDay = cursor.getInt(3) == 1,
                    location = cursor.getString(4)?.takeIf { it.isNotBlank() },
                    calendar = cursor.getString(5),
                )
            }
        }
        return found
    }

    override fun addEvent(
        title: String,
        start: Long,
        end: Long,
        allDay: Boolean,
        location: String?,
    ): CalendarEvent {
        requireCalendar()
        val (calendarId, calendarName) = writableCalendar()
            ?: throw AssistFlutterError("no_calendar", "No hay ningún calendario en el que escribir.")
        val values = ContentValues().apply {
            put(CalendarContract.Events.CALENDAR_ID, calendarId)
            put(CalendarContract.Events.TITLE, title)
            put(CalendarContract.Events.DTSTART, start)
            put(CalendarContract.Events.DTEND, end)
            put(CalendarContract.Events.ALL_DAY, if (allDay) 1 else 0)
            put(
                CalendarContract.Events.EVENT_TIMEZONE,
                if (allDay) "UTC" else TimeZone.getDefault().id,
            )
            location?.let { put(CalendarContract.Events.EVENT_LOCATION, it) }
        }
        context.contentResolver.insert(CalendarContract.Events.CONTENT_URI, values)
            ?: throw AssistFlutterError("insert_failed", "El calendario no aceptó el evento.")
        return CalendarEvent(title, start, end, allDay, location, calendarName)
    }

    private fun writableCalendar(): Pair<Long, String?>? {
        context.contentResolver.query(
            CalendarContract.Calendars.CONTENT_URI,
            arrayOf(
                CalendarContract.Calendars._ID,
                CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
            ),
            "${CalendarContract.Calendars.VISIBLE} = 1 AND " +
                "${CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL} >= " +
                "${CalendarContract.Calendars.CAL_ACCESS_CONTRIBUTOR}",
            null,
            "${CalendarContract.Calendars.IS_PRIMARY} DESC",
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                return cursor.getLong(0) to cursor.getString(1)
            }
        }
        return null
    }

    private fun requireCalendar() {
        if (!hasCalendarAccess()) {
            throw AssistFlutterError("no_permission", "Jarvis no tiene permiso de calendario.")
        }
    }

    private fun granted(permission: String): Boolean =
        context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    companion object {
        private const val MAX_EVENTS = 50
    }
}
