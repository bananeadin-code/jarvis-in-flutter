package com.bananeadincode.jarvis_in_flutter

import android.content.Context
import android.media.AudioManager
import android.view.KeyEvent

class MediaController(context: Context) : MediaHostApi {
    private val audio = context.getSystemService(AudioManager::class.java)

    override fun send(command: MediaCommand) {
        val code = when (command) {
            MediaCommand.PLAY -> KeyEvent.KEYCODE_MEDIA_PLAY
            MediaCommand.PAUSE -> KeyEvent.KEYCODE_MEDIA_PAUSE
            MediaCommand.TOGGLE -> KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE
            MediaCommand.NEXT -> KeyEvent.KEYCODE_MEDIA_NEXT
            MediaCommand.PREVIOUS -> KeyEvent.KEYCODE_MEDIA_PREVIOUS
        }
        audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, code))
        audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_UP, code))
    }

    override fun isPlaying(): Boolean = audio.isMusicActive

    override fun volume(): VolumeState = VolumeState(
        level = audio.getStreamVolume(AudioManager.STREAM_MUSIC).toLong(),
        max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC).toLong(),
    )

    override fun setVolume(level: Long): VolumeState {
        val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        audio.setStreamVolume(
            AudioManager.STREAM_MUSIC,
            level.toInt().coerceIn(0, max),
            AudioManager.FLAG_SHOW_UI,
        )
        return volume()
    }
}