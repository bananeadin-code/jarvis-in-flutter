package com.bananeadincode.jarvis_in_flutter

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager

class WakeController(private val context: Context) : WakeHostApi {
    override fun state(): WakeState = WakeState(
        enabled = WakeWordService.isEnabled(context),
        running = WakeWordService.active,
        customModel = WakeWordDetector.modelFor(context) == "jarvis.tflite",
        peakScore = WakeWordService.peakScore.toDouble(),
        audioLevel = WakeWordService.peakLevel.toLong(),
        chunks = WakeWordService.chunks,
        sensitivity = WakeWordService.loadSensitivity(context).key,
        error = WakeWordService.lastError,
    )

    override fun setSensitivity(level: String): WakeState {
        if (WakeSensitivity.entries.none { it.key == level }) {
            throw WakeFlutterError("invalid_level", "Sensibilidad no válida: $level")
        }
        WakeWordService.saveSensitivity(context, WakeSensitivity.from(level))
        return state()
    }

    override fun setEnabled(enabled: Boolean): WakeState {
        if (enabled &&
            context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            throw WakeFlutterError("no_permission", "Jarvis no tiene permiso de micrófono.")
        }
        WakeWordService.setEnabled(context, enabled)
        if (enabled) {
            WakeWordService.start(context)
        } else {
            WakeWordService.stop(context)
        }
        return state().copy(running = enabled)
    }

    fun resumeIfEnabled() {
        if (WakeWordService.isEnabled(context) && !WakeWordService.active) {
            runCatching { WakeWordService.start(context) }
        }
    }
}
