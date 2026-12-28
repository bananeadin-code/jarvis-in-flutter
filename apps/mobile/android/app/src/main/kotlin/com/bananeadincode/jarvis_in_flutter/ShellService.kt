package com.bananeadincode.jarvis_in_flutter

import android.content.res.Resources
import kotlin.system.exitProcess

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
    }
}
