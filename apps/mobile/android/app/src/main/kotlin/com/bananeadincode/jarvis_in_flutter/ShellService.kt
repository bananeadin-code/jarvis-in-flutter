package com.bananeadincode.jarvis_in_flutter

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.content.res.Resources
import kotlin.system.exitProcess
import org.json.JSONArray
import org.json.JSONObject

class ShellService : IShellService.Stub() {
    override fun destroy() {
        exitProcess(0)
    }

    override fun setWifi(enabled: Boolean): Int =
        run("cmd", "wifi", "set-wifi-enabled", if (enabled) "enabled" else "disabled")

    override fun setMobileData(enabled: Boolean): Int =
        run("svc", "data", if (enabled) "enable" else "disable")

    override fun setBluetooth(enabled: Boolean): Int =
        run("cmd", "bluetooth_manager", if (enabled) "enable" else "disable")

    override fun setBrightness(level: Int): Int {
        val manual = setAutoBrightness(false)
        if (manual != 0) {
            return manual
        }
        val value = level.coerceIn(1, brightnessMax())
        return run("settings", "put", "system", "screen_brightness", value.toString())
    }

    override fun setAutoBrightness(enabled: Boolean): Int =
        run("settings", "put", "system", "screen_brightness_mode", if (enabled) "1" else "0")

    override fun lockScreen(): Int = run("input", "keyevent", "KEYCODE_SLEEP")

    override fun setAirplaneMode(enabled: Boolean): Int =
        run("cmd", "connectivity", "airplane-mode", if (enabled) "enable" else "disable")

    override fun setLocation(enabled: Boolean): Int {
        val code = run("cmd", "location", "set-location-enabled", enabled.toString())
        if (code == 0) {
            return 0
        }
        return run("settings", "put", "secure", "location_mode", if (enabled) "3" else "0")
    }

    override fun setBatterySaver(enabled: Boolean): Int {
        val code = run("cmd", "power", "set-mode", if (enabled) "1" else "0")
        if (code == 0) {
            return 0
        }
        return run("settings", "put", "global", "low_power", if (enabled) "1" else "0")
    }

    override fun setDarkMode(enabled: Boolean): Int =
        run("cmd", "uimode", "night", if (enabled) "yes" else "no")

    @SuppressLint("MissingPermission")
    override fun bluetoothDevices(): String {
        val devices = JSONArray()
        val adapter = adapter() ?: return devices.toString()
        runCatching { adapter.bondedDevices }.getOrNull().orEmpty().forEach { device ->
            devices.put(
                JSONObject()
                    .put("name", runCatching { device.name }.getOrNull() ?: device.address)
                    .put("address", device.address)
                    .put("connected", isConnected(device)),
            )
        }
        return devices.toString()
    }

    @SuppressLint("MissingPermission")
    override fun setBluetoothConnection(address: String, connect: Boolean): Int {
        val adapter = adapter() ?: return NO_ADAPTER
        if (!adapter.isEnabled) {
            return BLUETOOTH_OFF
        }
        if (!BluetoothAdapter.checkBluetoothAddress(address)) {
            return NOT_PAIRED
        }
        val device = adapter.getRemoteDevice(address)
        if (device.bondState != BluetoothDevice.BOND_BONDED) {
            return NOT_PAIRED
        }
        return runCatching {
            val method = BluetoothDevice::class.java.getMethod(if (connect) "connect" else "disconnect")
            when (val result = method.invoke(device)) {
                is Int -> result
                is Boolean -> if (result) 0 else FAILED
                else -> 0
            }
        }.getOrElse { UNSUPPORTED }
    }

    @Suppress("DEPRECATION")
    private fun adapter(): BluetoothAdapter? = BluetoothAdapter.getDefaultAdapter()

    private fun isConnected(device: BluetoothDevice): Boolean = runCatching {
        BluetoothDevice::class.java.getMethod("isConnected").invoke(device) as Boolean
    }.getOrDefault(false)

    private fun brightnessMax(): Int {
        val resources = Resources.getSystem()
        val id = resources.getIdentifier(
            "config_screenBrightnessSettingMaximum",
            "integer",
            "android",
        )
        return if (id != 0) resources.getInteger(id) else DEFAULT_BRIGHTNESS_MAX
    }

    private fun run(vararg command: String): Int {
        val process = ProcessBuilder(*command).redirectErrorStream(true).start()
        process.inputStream.readBytes()
        return process.waitFor()
    }

    companion object {
        private const val DEFAULT_BRIGHTNESS_MAX = 255
        private const val NO_ADAPTER = -1
        private const val BLUETOOTH_OFF = -2
        private const val NOT_PAIRED = -3
        private const val UNSUPPORTED = -4
        private const val FAILED = -5
    }
}
