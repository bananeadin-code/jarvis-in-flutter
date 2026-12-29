package com.bananeadincode.jarvis_in_flutter

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.content.pm.PackageManager
import android.os.IBinder
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import org.json.JSONArray
import rikka.shizuku.Shizuku

class SystemController(private val context: Context) : SystemHostApi {
    private var shell: IShellService? = null
    private var connecting: CompletableDeferred<IShellService?>? = null

    private val args = Shizuku.UserServiceArgs(
        ComponentName(context.packageName, ShellService::class.java.name),
    )
        .daemon(false)
        .processNameSuffix("shell")
        .tag("jarvis-shell")
        .version(3)

    private val connection = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, binder: IBinder?) {
            shell = binder?.let { IShellService.Stub.asInterface(it) }
            connecting?.complete(shell)
            connecting = null
        }

        override fun onServiceDisconnected(name: ComponentName?) {
            shell = null
        }
    }

    override fun shizukuState(): ShizukuState {
        val running = Shizuku.pingBinder()
        val granted = running &&
            !Shizuku.isPreV11() &&
            Shizuku.checkSelfPermission() == PackageManager.PERMISSION_GRANTED
        return ShizukuState(installed = isInstalled(), running = running, granted = granted)
    }

    override fun requestShizuku() {
        if (!Shizuku.pingBinder()) {
            context.packageManager.getLaunchIntentForPackage(SHIZUKU_PACKAGE)
                ?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                ?.let(context::startActivity)
            return
        }
        if (Shizuku.checkSelfPermission() != PackageManager.PERMISSION_GRANTED) {
            Shizuku.requestPermission(REQUEST_CODE)
        }
    }

    override suspend fun setWifi(enabled: Boolean): Long = runShell { it.setWifi(enabled) }

    override suspend fun setMobileData(enabled: Boolean): Long =
        runShell { it.setMobileData(enabled) }

    override suspend fun setBluetooth(enabled: Boolean): Long =
        runShell { it.setBluetooth(enabled) }

    override suspend fun setBrightness(level: Long): Long =
        runShell { it.setBrightness(level.toInt()) }

    override suspend fun setAutoBrightness(enabled: Boolean): Long =
        runShell { it.setAutoBrightness(enabled) }

    override suspend fun lockScreen(): Long = runShell { it.lockScreen() }

    override suspend fun setAirplaneMode(enabled: Boolean): Long =
        runShell { it.setAirplaneMode(enabled) }

    override suspend fun setLocation(enabled: Boolean): Long =
        runShell { it.setLocation(enabled) }

    override suspend fun setBatterySaver(enabled: Boolean): Long =
        runShell { it.setBatterySaver(enabled) }

    override suspend fun setDarkMode(enabled: Boolean): Long =
        runShell { it.setDarkMode(enabled) }

    override suspend fun setBluetoothConnection(address: String, connect: Boolean): Long =
        runShell { it.setBluetoothConnection(address, connect) }

    override suspend fun bluetoothDevices(): List<PairedDevice> {
        val service = shellOrThrow()
        val raw = withContext(Dispatchers.IO) { service.bluetoothDevices() }
        val array = JSONArray(raw)
        return List(array.length()) { index ->
            val device = array.getJSONObject(index)
            PairedDevice(
                name = device.optString("name"),
                address = device.optString("address"),
                connected = device.optBoolean("connected"),
            )
        }
    }

    private suspend fun runShell(action: (IShellService) -> Int): Long {
        val service = shellOrThrow()
        return withContext(Dispatchers.IO) { action(service).toLong() }
    }

    private suspend fun shellOrThrow(): IShellService {
        if (!shizukuState().granted) {
            throw SystemFlutterError("no_shizuku", "Shizuku no está activo.")
        }
        return connect()
            ?: throw SystemFlutterError("no_shell", "No se pudo iniciar el servicio.")
    }

    private suspend fun connect(): IShellService? {
        shell?.let {
            if (it.asBinder().pingBinder()) {
                return it
            }
            shell = null
        }
        val pending = connecting ?: CompletableDeferred<IShellService?>().also {
            connecting = it
            Shizuku.bindUserService(args, connection)
        }
        val service = withTimeoutOrNull(BIND_TIMEOUT_MS) { pending.await() }
        if (service == null && connecting === pending) {
            connecting = null
        }
        return service
    }

    private fun isInstalled(): Boolean = try {
        context.packageManager.getPackageInfo(SHIZUKU_PACKAGE, 0)
        true
    } catch (error: PackageManager.NameNotFoundException) {
        false
    }

    companion object {
        private const val SHIZUKU_PACKAGE = "moe.shizuku.privileged.api"
        private const val REQUEST_CODE = 7
        private const val BIND_TIMEOUT_MS = 5000L
    }
}
