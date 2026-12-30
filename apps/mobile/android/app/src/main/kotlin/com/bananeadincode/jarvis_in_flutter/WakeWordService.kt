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
import android.media.audiofx.AutomaticGainControl
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.os.Process
import android.os.SystemClock
import kotlin.concurrent.thread

class WakeWordService : Service() {
    @Volatile
    private var running = false
    private var worker: Thread? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var gain: AutomaticGainControl? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            setEnabled(this, false)
            stopSelf()
            return START_NOT_STICKY
        }
        loadSensitivity(this)
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            stopSelf()
            return START_NOT_STICKY
        }
        startInForeground()
        acquireWakeLock()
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
        takeTriggerAudio()
        wakeLock?.takeIf { it.isHeld }?.release()
        wakeLock = null
        super.onDestroy()
    }

    private fun acquireWakeLock() {
        if (wakeLock?.isHeld == true) {
            return
        }
        wakeLock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "Jarvis:wake-word")
            .apply {
                setReferenceCounted(false)
                acquire()
            }
    }

    @SuppressLint("MissingPermission")
    private fun listen() {
        Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
        val detector = try {
            WakeWordDetector(this, WakeWordDetector.modelFor(this))
        } catch (error: Throwable) {
            lastError = "No se pudieron cargar los modelos: ${error.message ?: error.javaClass.simpleName}"
            running = false
            stopSelf()
            return
        }
        lastError = null
        var recorder: AudioRecord? = null
        val chunk = ShortArray(WakeWordDetector.CHUNK)
        val recent = AudioRingBuffer(TRIGGER_AUDIO_SAMPLES)
        var lastTrigger = 0L
        var streak = 0
        try {
            while (running) {
                if (paused()) {
                    closeRecorder(recorder)
                    recorder = null
                    recent.clear()
                    streak = 0
                    Thread.sleep(PAUSE_POLL_MS)
                    continue
                }
                val source = recorder ?: openRecorder()?.also { recorder = it }
                if (source == null) {
                    Thread.sleep(PAUSE_POLL_MS)
                    continue
                }
                if (!readChunk(source, chunk)) {
                    lastError = "El micrófono dejó de entregar audio."
                    closeRecorder(recorder)
                    recorder = null
                    recent.clear()
                    continue
                }
                recent.write(chunk)
                val score = try {
                    detector.process(chunk)
                } catch (error: Exception) {
                    lastError = "El detector falló: ${error.message ?: error.javaClass.simpleName}"
                    Thread.sleep(PAUSE_POLL_MS)
                    continue
                }
                val now = SystemClock.elapsedRealtime()
                track(chunk, score, now)
                val level = sensitivity
                streak = if (score >= level.threshold) streak + 1 else 0
                if (streak >= level.patience && now - lastTrigger > COOLDOWN_MS) {
                    lastTrigger = now
                    triggeredAt = now
                    streak = 0
                    keepTriggerAudio(recent.snapshot(), now)
                    recent.clear()
                    closeRecorder(recorder)
                    recorder = null
                    openJarvis()
                }
            }
        } finally {
            closeRecorder(recorder)
            recent.clear()
            detector.close()
        }
    }

    private fun track(chunk: ShortArray, score: Float, now: Long) {
        var sum = 0.0
        chunk.forEach { sum += it.toDouble() * it }
        val rms = kotlin.math.sqrt(sum / chunk.size) / Short.MAX_VALUE
        val level = (rms * LEVEL_SCALE).toInt().coerceIn(0, 100)
        if (now - peakAt > PEAK_WINDOW_MS) {
            peakScore = 0f
            peakLevel = 0
            peakAt = now
        }
        peakScore = maxOf(peakScore, score)
        peakLevel = maxOf(peakLevel, level)
        chunks++
        if (now - notifiedAt > NOTIFY_EVERY_MS) {
            notifiedAt = now
            val manager = getSystemService(NotificationManager::class.java)
            manager.notify(
                NOTIFICATION_ID,
                notification(
                    "Audio ${peakLevel}% · puntuación máxima " +
                        String.format(java.util.Locale.ROOT, "%.2f", peakScore) +
                        " (dispara en ${String.format(java.util.Locale.ROOT, "%.2f", sensitivity.threshold)})",
                ),
            )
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
        }.getOrNull()
        if (recorder == null || recorder.state != AudioRecord.STATE_INITIALIZED) {
            recorder?.release()
            lastError = "No se pudo abrir el micrófono."
            return null
        }
        recorder.startRecording()
        if (recorder.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
            recorder.release()
            lastError = "Otra app está usando el micrófono."
            return null
        }
        if (AutomaticGainControl.isAvailable()) {
            gain = runCatching {
                AutomaticGainControl.create(recorder.audioSessionId)?.apply { enabled = true }
            }.getOrNull()
        }
        return recorder
    }

    private fun closeRecorder(recorder: AudioRecord?) {
        gain?.release()
        gain = null
        recorder?.release()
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

    private fun notification(text: String): Notification {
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
        return builder
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle("Jarvis está atento")
            .setContentText(text)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .addAction(
                Notification.Action.Builder(null, "Dejar de escuchar", stop).build(),
            )
            .build()
    }

    private fun startInForeground() {
        val word = if (WakeWordDetector.modelFor(this) == "jarvis.tflite") "Jarvis" else "Hey Jarvis"
        val notification = notification("Di «$word» para hablarle.")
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
        private const val SENSITIVITY = "sensitivity"
        private const val COOLDOWN_MS = 3_000L
        private const val TRIGGER_GRACE_MS = 20_000L
        private const val PAUSE_POLL_MS = 200L
        private const val WORKER_JOIN_MS = 1_000L
        private const val PEAK_WINDOW_MS = 5_000L
        private const val NOTIFY_EVERY_MS = 3_000L
        private const val LEVEL_SCALE = 400.0
        private const val TRIGGER_AUDIO_SAMPLES = WakeWordDetector.SAMPLE_RATE * 2
        private const val TRIGGER_AUDIO_TTL_MS = 30_000L

        private val triggerAudioLock = Any()
        private var triggerAudio: ShortArray? = null
        private var triggerAudioAt = 0L

        private fun keepTriggerAudio(samples: ShortArray, now: Long) {
            synchronized(triggerAudioLock) {
                triggerAudio = samples
                triggerAudioAt = now
            }
        }

        fun takeTriggerAudio(): ShortArray? = synchronized(triggerAudioLock) {
            val samples = triggerAudio
            triggerAudio = null
            samples?.takeIf { SystemClock.elapsedRealtime() - triggerAudioAt <= TRIGGER_AUDIO_TTL_MS }
        }

        @Volatile
        var lastError: String? = null
            private set

        @Volatile
        var peakScore = 0f
            private set

        @Volatile
        var peakLevel = 0
            private set

        @Volatile
        var chunks = 0L
            private set

        @Volatile
        private var peakAt = 0L

        @Volatile
        private var notifiedAt = 0L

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

        @Volatile
        var sensitivity = WakeSensitivity.MEDIUM
            private set

        fun loadSensitivity(context: Context): WakeSensitivity {
            val stored = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
                .getString(SENSITIVITY, null)
            return WakeSensitivity.from(stored).also { sensitivity = it }
        }

        fun saveSensitivity(context: Context, level: WakeSensitivity) {
            context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
                .edit()
                .putString(SENSITIVITY, level.key)
                .apply()
            sensitivity = level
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

enum class WakeSensitivity(val key: String, val threshold: Float, val patience: Int) {
    LOW("baja", 0.55f, 2),
    MEDIUM("media", 0.4f, 2),
    HIGH("alta", 0.3f, 1),
    ;

    companion object {
        fun from(key: String?): WakeSensitivity = entries.firstOrNull { it.key == key } ?: MEDIUM
    }
}
