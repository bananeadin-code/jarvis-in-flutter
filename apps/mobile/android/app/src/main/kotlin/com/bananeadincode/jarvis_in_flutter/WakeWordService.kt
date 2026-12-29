package com.bananeadincode.jarvis_in_flutter

import android.Manifest
import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Build
import android.os.IBinder
import android.os.SystemClock
import kotlin.concurrent.thread

class WakeWordService : Service() {
    @Volatile
    private var running = false
    private var worker: Thread? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            setEnabled(this, false)
            stopSelf()
            return START_NOT_STICKY
        }
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            stopSelf()
            return START_NOT_STICKY
        }
        startInForeground()
        if (!running) {
            running = true
            active = true
            worker = thread(name = "jarvis-wake-word") { listen() }
        }
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        active = false
        worker?.join(WORKER_JOIN_MS)
        worker = null
        super.onDestroy()
    }

    @SuppressLint("MissingPermission")
    private fun listen() {
        val detector = runCatching {
            WakeWordDetector(this, WakeWordDetector.modelFor(this))
        }.getOrElse {
            running = false
            stopSelf()
            return
        }
        var recorder: AudioRecord? = null
        val chunk = ShortArray(WakeWordDetector.CHUNK)
        var lastTrigger = 0L
        try {
            while (running) {
                if (paused()) {
                    recorder?.release()
                    recorder = null
                    Thread.sleep(PAUSE_POLL_MS)
                    continue
                }
                val source = recorder ?: openRecorder()?.also { recorder = it }
                if (source == null) {
                    Thread.sleep(PAUSE_POLL_MS)
                    continue
                }
                if (!readChunk(source, chunk)) {
                    recorder?.release()
                    recorder = null
                    continue
                }
                val score = detector.process(chunk)
                val now = SystemClock.elapsedRealtime()
                if (score >= THRESHOLD && now - lastTrigger > COOLDOWN_MS) {
                    lastTrigger = now
                    triggeredAt = now
                    recorder?.release()
                    recorder = null
                    openJarvis()
                }
            }
        } finally {
            recorder?.release()
            detector.close()
        }
    }

    @SuppressLint("MissingPermission")
    private fun openRecorder(): AudioRecord? {
        val minimum = AudioRecord.getMinBufferSize(
            WakeWordDetector.SAMPLE_RATE,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
        )
        val recorder = runCatching {
            AudioRecord(
                MediaRecorder.AudioSource.VOICE_RECOGNITION,
                WakeWordDetector.SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                maxOf(minimum, WakeWordDetector.CHUNK * 4),
            )
        }.getOrNull() ?: return null
        if (recorder.state != AudioRecord.STATE_INITIALIZED) {
            recorder.release()
            return null
        }
        recorder.startRecording()
        return recorder
    }

    private fun readChunk(recorder: AudioRecord, chunk: ShortArray): Boolean {
        var offset = 0
        while (offset < chunk.size && running) {
            val read = recorder.read(chunk, offset, chunk.size - offset)
            if (read <= 0) {
                return false
            }
            offset += read
        }
        return offset == chunk.size
    }

    private fun openJarvis() {
        startActivity(
            Intent(this, MainActivity::class.java)
                .setAction(Intent.ACTION_VOICE_COMMAND)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        )
    }

    private fun startInForeground() {
        val manager = getSystemService(NotificationManager::class.java)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "Palabra de activación", NotificationManager.IMPORTANCE_LOW),
            )
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val stop = PendingIntent.getService(
            this,
            0,
            Intent(this, WakeWordService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = builder
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle("Jarvis está atento")
            .setContentText("Di «Jarvis» para hablarle.")
            .setOngoing(true)
            .addAction(
                Notification.Action.Builder(null, "Dejar de escuchar", stop).build(),
            )
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    companion object {
        private const val ACTION_STOP = "com.bananeadincode.jarvis.STOP_WAKE_WORD"
        private const val CHANNEL = "wake_word"
        private const val NOTIFICATION_ID = 7301
        private const val PREFERENCES = "jarvis_wake_word"
        private const val ENABLED = "enabled"
        private const val THRESHOLD = 0.5f
        private const val COOLDOWN_MS = 3_000L
        private const val TRIGGER_GRACE_MS = 20_000L
        private const val PAUSE_POLL_MS = 200L
        private const val WORKER_JOIN_MS = 1_000L

        @Volatile
        var active = false
            private set

        @Volatile
        private var held = false

        @Volatile
        private var triggeredAt = 0L

        fun hold() {
            held = true
        }

        fun release() {
            held = false
            triggeredAt = 0L
        }

        fun isEnabled(context: Context): Boolean =
            context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
                .getBoolean(ENABLED, false)

        fun setEnabled(context: Context, enabled: Boolean) {
            context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
                .edit()
                .putBoolean(ENABLED, enabled)
                .apply()
        }

        fun start(context: Context) {
            val intent = Intent(context, WakeWordService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, WakeWordService::class.java))
        }

        private fun paused(): Boolean =
            held || SystemClock.elapsedRealtime() - triggeredAt < TRIGGER_GRACE_MS
    }
}
