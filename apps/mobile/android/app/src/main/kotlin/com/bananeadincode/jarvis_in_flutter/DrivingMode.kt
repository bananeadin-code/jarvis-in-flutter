package com.bananeadincode.jarvis_in_flutter

import android.app.NotificationManager
import android.content.Context
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build

object DrivingMode {
    private const val PREFERENCES = "jarvis_driving"
    private const val CAR = "car"
    private const val ACTIVE = "active"
    private const val MANUAL = "manual"
    private const val CHANGED_DND = "changed_dnd"

    fun isActive(context: Context): Boolean = preferences(context).getBoolean(ACTIVE, false)

    fun state(context: Context): DrivingState {
        val preferences = preferences(context)
        val car = preferences.getString(CAR, null)
        return DrivingState(
            active = preferences.getBoolean(ACTIVE, false),
            manual = preferences.getBoolean(MANUAL, false),
            carConnected = car != null && car in carOutputs(context),
            carName = car,
        )
    }

    fun set(context: Context, active: Boolean) {
        if (active) enter(context, manual = true) else exit(context)
    }

    fun rememberCurrentCar(context: Context): String? {
        val car = carOutputs(context).firstOrNull() ?: return null
        preferences(context).edit().putString(CAR, car).apply()
        update(context)
        return car
    }

    fun forgetCar(context: Context) {
        preferences(context).edit().remove(CAR).apply()
    }

    fun update(context: Context) {
        val preferences = preferences(context)
        val car = preferences.getString(CAR, null) ?: return
        val connected = car in carOutputs(context)
        val active = preferences.getBoolean(ACTIVE, false)
        if (connected && !active) {
            enter(context, manual = false)
        } else if (!connected && active && !preferences.getBoolean(MANUAL, false)) {
            exit(context)
        }
    }

    private fun enter(context: Context, manual: Boolean) {
        val preferences = preferences(context)
        if (preferences.getBoolean(ACTIVE, false)) {
            if (manual) {
                preferences.edit().putBoolean(MANUAL, true).apply()
            }
            return
        }
        val notifications = context.getSystemService(NotificationManager::class.java)
        var changed = false
        if (notifications.isNotificationPolicyAccessGranted &&
            notifications.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_ALL
        ) {
            notifications.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_PRIORITY)
            changed = true
        }
        preferences.edit()
            .putBoolean(ACTIVE, true)
            .putBoolean(MANUAL, manual)
            .putBoolean(CHANGED_DND, changed)
            .apply()
    }

    private fun exit(context: Context) {
        val preferences = preferences(context)
        if (!preferences.getBoolean(ACTIVE, false)) {
            return
        }
        val notifications = context.getSystemService(NotificationManager::class.java)
        if (preferences.getBoolean(CHANGED_DND, false) &&
            notifications.isNotificationPolicyAccessGranted &&
            notifications.currentInterruptionFilter ==
            NotificationManager.INTERRUPTION_FILTER_PRIORITY
        ) {
            notifications.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_ALL)
        }
        preferences.edit()
            .putBoolean(ACTIVE, false)
            .putBoolean(MANUAL, false)
            .putBoolean(CHANGED_DND, false)
            .apply()
    }

    private fun carOutputs(context: Context): List<String> {
        val types = mutableSetOf(
            AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
            AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            types += AudioDeviceInfo.TYPE_BLE_HEADSET
            types += AudioDeviceInfo.TYPE_BLE_SPEAKER
        }
        return context.getSystemService(AudioManager::class.java)
            .getDevices(AudioManager.GET_DEVICES_OUTPUTS)
            .filter { it.type in types }
            .map { it.productName.toString() }
            .filter { it.isNotBlank() }
            .distinct()
    }

    private fun preferences(context: Context) =
        context.applicationContext.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
}
