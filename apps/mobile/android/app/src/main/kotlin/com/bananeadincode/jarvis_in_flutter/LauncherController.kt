package com.bananeadincode.jarvis_in_flutter

import android.app.Activity
import android.app.KeyguardManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.os.Build
import android.provider.Settings
import android.speech.RecognizerIntent

class LauncherController(private val activity: Activity) : LauncherHostApi {
    private val keyguard = activity.getSystemService(KeyguardManager::class.java)
    private var pending: AssistLaunch? = null

    fun handle(intent: Intent?) {
        if (intent?.action !in ASSIST_ACTIONS) {
            return
        }
        val locked = keyguard.isKeyguardLocked
        if (locked) {
            showOverLock(true)
        }
        pending = AssistLaunch(locked = locked)
    }

    fun onStop() {
        showOverLock(false)
    }

    override fun takeLaunch(): AssistLaunch? {
        val launch = pending
        pending = null
        return launch
    }

    override fun isLocked(): Boolean = keyguard.isKeyguardLocked

    override fun endLockedSession() {
        showOverLock(false)
    }

    override fun openAssistantSettings() {
        val candidates = listOf(
            Intent(Settings.ACTION_VOICE_INPUT_SETTINGS),
            Intent(Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS),
            Intent(Settings.ACTION_SETTINGS),
        )
        for (intent in candidates) {
            try {
                activity.startActivity(intent)
                return
            } catch (error: ActivityNotFoundException) {
                continue
            }
        }
    }

    private fun showOverLock(enabled: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            activity.setShowWhenLocked(enabled)
            activity.setTurnScreenOn(enabled)
        }
    }

    companion object {
        private val ASSIST_ACTIONS = setOf(
            Intent.ACTION_ASSIST,
            Intent.ACTION_VOICE_COMMAND,
            RecognizerIntent.ACTION_VOICE_SEARCH_HANDS_FREE,
        )
    }
}
