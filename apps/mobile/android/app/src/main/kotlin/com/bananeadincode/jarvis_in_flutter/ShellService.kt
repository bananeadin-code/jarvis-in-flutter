package com.bananeadincode.jarvis_in_flutter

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

    private fun run(vararg command: String): Int {
        val process = ProcessBuilder(*command).redirectErrorStream(true).start()
        process.inputStream.readBytes()
        return process.waitFor()
    }
}