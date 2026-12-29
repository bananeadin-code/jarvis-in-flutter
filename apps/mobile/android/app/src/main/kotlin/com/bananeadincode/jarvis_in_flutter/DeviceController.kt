package com.bananeadincode.jarvis_in_flutter

import android.app.NotificationManager
import android.app.SearchManager
import android.bluetooth.BluetoothManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.res.Resources
import android.hardware.camera2.CameraAccessException
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.AlarmClock
import android.provider.MediaStore
import android.provider.Settings

class DeviceController(private val context: Context) : DeviceHostApi {
    private val audio = context.getSystemService(AudioManager::class.java)
    private val notifications = context.getSystemService(NotificationManager::class.java)
    private val cameras = context.getSystemService(CameraManager::class.java)
    private val torchCamera: String? = findTorchCamera()
    private var torchOn = false

    init {
        cameras.registerTorchCallback(
            object : CameraManager.TorchCallback() {
                override fun onTorchModeChanged(cameraId: String, enabled: Boolean) {
                    if (cameraId == torchCamera) {
                        torchOn = enabled
                    }
                }
            },
            Handler(Looper.getMainLooper()),
        )
    }

    override fun status(): DeviceStatus {
        val battery = context.getSystemService(BatteryManager::class.java)
        val resolver = context.contentResolver
        return DeviceStatus(
            battery = battery.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY).toLong(),
            charging = battery.isCharging,
            torch = torchOn,
            ringer = when (audio.ringerMode) {
                AudioManager.RINGER_MODE_SILENT -> RingerMode.SILENT
                AudioManager.RINGER_MODE_VIBRATE -> RingerMode.VIBRATE
                else -> RingerMode.NORMAL
            },
            dnd = when (notifications.currentInterruptionFilter) {
                NotificationManager.INTERRUPTION_FILTER_PRIORITY -> DndMode.PRIORITY
                NotificationManager.INTERRUPTION_FILTER_ALARMS -> DndMode.ALARMS
                NotificationManager.INTERRUPTION_FILTER_NONE -> DndMode.TOTAL
                else -> DndMode.OFF
            },
            policyAccess = notifications.isNotificationPolicyAccessGranted,
            brightness = Settings.System.getInt(
                resolver,
                Settings.System.SCREEN_BRIGHTNESS,
                0,
            ).toLong(),
            brightnessMax = brightnessMax().toLong(),
            autoBrightness = Settings.System.getInt(
                resolver,
                Settings.System.SCREEN_BRIGHTNESS_MODE,
                Settings.System.SCREEN_BRIGHTNESS_MODE_MANUAL,
            ) == Settings.System.SCREEN_BRIGHTNESS_MODE_AUTOMATIC,
            wifi = context.getSystemService(WifiManager::class.java).isWifiEnabled,
            bluetooth = bluetoothEnabled(),
            network = activeNetwork(),
            audioOutputs = audioOutputs(),
            background = Settings.canDrawOverlays(context),
        )
    }

    override fun streamVolume(stream: AudioStream): StreamVolume {
        val type = streamType(stream)
        return StreamVolume(
            level = audio.getStreamVolume(type).toLong(),
            max = audio.getStreamMaxVolume(type).toLong(),
        )
    }

    override fun setStreamVolume(stream: AudioStream, level: Long): StreamVolume {
        val type = streamType(stream)
        val max = audio.getStreamMaxVolume(type)
        try {
            audio.setStreamVolume(type, level.toInt().coerceIn(0, max), AudioManager.FLAG_SHOW_UI)
        } catch (error: SecurityException) {
            throw noPolicyAccess()
        }
        return streamVolume(stream)
    }

    override fun canDrawOverlays(): Boolean = Settings.canDrawOverlays(context)

    override fun openOverlaySettings() {
        context.startActivity(
            Intent(
                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                Uri.parse("package:${context.packageName}"),
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    private fun streamType(stream: AudioStream): Int = when (stream) {
        AudioStream.RING -> AudioManager.STREAM_RING
        AudioStream.ALARM -> AudioManager.STREAM_ALARM
        AudioStream.NOTIFICATION -> AudioManager.STREAM_NOTIFICATION
        AudioStream.CALL -> AudioManager.STREAM_VOICE_CALL
    }

    override fun setTorch(enabled: Boolean) {
        val camera = torchCamera
            ?: throw DeviceFlutterError("no_torch", "Este teléfono no tiene linterna.")
        try {
            cameras.setTorchMode(camera, enabled)
        } catch (error: CameraAccessException) {
            throw DeviceFlutterError("torch_busy", "La cámara está en uso.")
        }
    }

    override fun hasPolicyAccess(): Boolean = notifications.isNotificationPolicyAccessGranted

    override fun openPolicySettings() {
        context.startActivity(
            Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    override fun setDnd(mode: DndMode) {
        requirePolicyAccess()
        notifications.setInterruptionFilter(
            when (mode) {
                DndMode.OFF -> NotificationManager.INTERRUPTION_FILTER_ALL
                DndMode.PRIORITY -> NotificationManager.INTERRUPTION_FILTER_PRIORITY
                DndMode.ALARMS -> NotificationManager.INTERRUPTION_FILTER_ALARMS
                DndMode.TOTAL -> NotificationManager.INTERRUPTION_FILTER_NONE
            },
        )
    }

    override fun setRinger(mode: RingerMode) {
        try {
            audio.ringerMode = when (mode) {
                RingerMode.NORMAL -> AudioManager.RINGER_MODE_NORMAL
                RingerMode.VIBRATE -> AudioManager.RINGER_MODE_VIBRATE
                RingerMode.SILENT -> AudioManager.RINGER_MODE_SILENT
            }
        } catch (error: SecurityException) {
            throw noPolicyAccess()
        }
    }

    override fun setAlarm(hour: Long, minute: Long, label: String?, days: List<Long>): Boolean {
        val intent = Intent(AlarmClock.ACTION_SET_ALARM)
            .putExtra(AlarmClock.EXTRA_HOUR, hour.toInt())
            .putExtra(AlarmClock.EXTRA_MINUTES, minute.toInt())
            .putExtra(AlarmClock.EXTRA_SKIP_UI, true)
        label?.let { intent.putExtra(AlarmClock.EXTRA_MESSAGE, it) }
        if (days.isNotEmpty()) {
            intent.putIntegerArrayListExtra(
                AlarmClock.EXTRA_DAYS,
                ArrayList(days.map { it.toInt() }),
            )
        }
        return launch(intent)
    }

    override fun setTimer(seconds: Long, label: String?): Boolean {
        val intent = Intent(AlarmClock.ACTION_SET_TIMER)
            .putExtra(AlarmClock.EXTRA_LENGTH, seconds.toInt())
            .putExtra(AlarmClock.EXTRA_SKIP_UI, true)
        label?.let { intent.putExtra(AlarmClock.EXTRA_MESSAGE, it) }
        return launch(intent)
    }

    override fun launchableApps(): List<LaunchableApp> {
        val manager = context.packageManager
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return manager.queryIntentActivities(launcher, 0)
            .filter { it.activityInfo.packageName != context.packageName }
            .distinctBy { it.activityInfo.packageName }
            .map {
                LaunchableApp(
                    label = it.loadLabel(manager).toString(),
                    packageName = it.activityInfo.packageName,
                )
            }
    }

    override fun openApp(packageName: String): Boolean {
        val intent = context.packageManager.getLaunchIntentForPackage(packageName)
            ?: return false
        return launch(intent)
    }

    override fun playFromSearch(
        query: String,
        focus: MediaFocus,
        artist: String?,
        packageName: String?,
    ): Boolean {
        val intent = Intent(MediaStore.INTENT_ACTION_MEDIA_PLAY_FROM_SEARCH)
            .putExtra(SearchManager.QUERY, listOfNotNull(query, artist).joinToString(" "))
        when (focus) {
            MediaFocus.ANY -> intent.putExtra(MediaStore.EXTRA_MEDIA_FOCUS, "vnd.android.cursor.item/*")
            MediaFocus.PLAYLIST -> intent
                .putExtra(MediaStore.EXTRA_MEDIA_FOCUS, MediaStore.Audio.Playlists.ENTRY_CONTENT_TYPE)
                .putExtra(MediaStore.EXTRA_MEDIA_PLAYLIST, query)
            MediaFocus.ARTIST -> intent
                .putExtra(MediaStore.EXTRA_MEDIA_FOCUS, MediaStore.Audio.Artists.ENTRY_CONTENT_TYPE)
                .putExtra(MediaStore.EXTRA_MEDIA_ARTIST, query)
            MediaFocus.ALBUM -> intent
                .putExtra(MediaStore.EXTRA_MEDIA_FOCUS, MediaStore.Audio.Albums.ENTRY_CONTENT_TYPE)
                .putExtra(MediaStore.EXTRA_MEDIA_ALBUM, query)
            MediaFocus.SONG -> intent
                .putExtra(MediaStore.EXTRA_MEDIA_FOCUS, MediaStore.Audio.Media.ENTRY_CONTENT_TYPE)
                .putExtra(MediaStore.EXTRA_MEDIA_TITLE, query)
        }
        if (artist != null && (focus == MediaFocus.ALBUM || focus == MediaFocus.SONG)) {
            intent.putExtra(MediaStore.EXTRA_MEDIA_ARTIST, artist)
        }
        packageName?.let { intent.setPackage(it) }
        return launch(intent)
    }

    override fun navigate(destination: String, mode: String): Boolean {
        val travel = if (mode in TRAVEL_MODES) mode else "d"
        val encoded = Uri.encode(destination)
        val maps = Intent(
            Intent.ACTION_VIEW,
            Uri.parse("google.navigation:q=$encoded&mode=$travel"),
        ).setPackage(MAPS_PACKAGE)
        return launch(maps) || launch(Intent(Intent.ACTION_VIEW, Uri.parse("geo:0,0?q=$encoded")))
    }

    private fun launch(intent: Intent): Boolean {
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (intent.resolveActivity(context.packageManager) == null) {
            return false
        }
        return try {
            context.startActivity(intent)
            true
        } catch (error: ActivityNotFoundException) {
            false
        }
    }

    private fun requirePolicyAccess() {
        if (!notifications.isNotificationPolicyAccessGranted) {
            throw noPolicyAccess()
        }
    }

    private fun noPolicyAccess() = DeviceFlutterError(
        "no_policy",
        "Jarvis no tiene acceso a No molestar.",
    )

    private fun findTorchCamera(): String? {
        val withFlash = cameras.cameraIdList.filter {
            cameras.getCameraCharacteristics(it)
                .get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
        }
        return withFlash.firstOrNull {
            cameras.getCameraCharacteristics(it)
                .get(CameraCharacteristics.LENS_FACING) == CameraCharacteristics.LENS_FACING_BACK
        } ?: withFlash.firstOrNull()
    }

    private fun brightnessMax(): Int {
        val resources = Resources.getSystem()
        val id = resources.getIdentifier(
            "config_screenBrightnessSettingMaximum",
            "integer",
            "android",
        )
        return if (id != 0) resources.getInteger(id) else DEFAULT_BRIGHTNESS_MAX
    }

    private fun bluetoothEnabled(): Boolean = try {
        context.getSystemService(BluetoothManager::class.java)?.adapter?.isEnabled == true
    } catch (error: SecurityException) {
        false
    }

    private fun activeNetwork(): ActiveNetwork {
        val connectivity = context.getSystemService(ConnectivityManager::class.java)
        val capabilities = connectivity.getNetworkCapabilities(connectivity.activeNetwork)
            ?: return ActiveNetwork.NONE
        return when {
            capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> ActiveNetwork.WIFI
            capabilities.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) ->
                ActiveNetwork.MOBILE
            else -> ActiveNetwork.OTHER
        }
    }

    private fun audioOutputs(): List<String> {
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
        return audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
            .filter { it.type in types }
            .map { it.productName.toString() }
            .filter { it.isNotBlank() }
            .distinct()
    }

    companion object {
        private const val MAPS_PACKAGE = "com.google.android.apps.maps"
        private const val DEFAULT_BRIGHTNESS_MAX = 255
        private val TRAVEL_MODES = setOf("d", "w", "b")
    }
}
