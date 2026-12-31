package com.bananeadincode.jarvis_in_flutter

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONObject

class SpeakerController(private val context: Context) : SpeakerHostApi {
    private val store = VoiceProfileStore(context)
    private val takes = mutableListOf<FloatArray>()
    private val lock = Mutex()
    private var embedder: SpeakerEmbedder? = null

    override fun state(): SpeakerState = SpeakerState(
        enrolled = store.exists(),
        takes = takes.size.toLong(),
        minTakes = MIN_TAKES.toLong(),
        maxTakes = MAX_TAKES.toLong(),
    )

    override suspend fun recordTake(): TakeResult = work {
        if (takes.size >= MAX_TAKES) {
            throw SpeakerFlutterError("too_many", "Ya hay $MAX_TAKES grabaciones; termina el registro.")
        }
        val speech = SpeechTrim.trim(record())
        if (speech.size < MIN_SPEECH_SAMPLES) {
            return@work TakeResult(
                accepted = false,
                takes = takes.size.toLong(),
                message = "No te he oído bien. Acércate un poco y di «Jarvis» otra vez.",
            )
        }
        val embedding = embedder().embed(speech)
        val similarity = if (takes.isEmpty()) {
            null
        } else {
            SpeakerEmbedder.cosine(embedding, SpeakerEmbedder.average(takes)).toDouble()
        }
        if (similarity != null && takes.size >= CHECK_FROM_TAKES && similarity < MIN_SIMILARITY) {
            return@work TakeResult(
                accepted = false,
                takes = takes.size.toLong(),
                message = "Esta grabación no se parece a las anteriores. Repítela sin ruido de fondo.",
                similarity = similarity,
            )
        }
        takes += embedding
        TakeResult(
            accepted = true,
            takes = takes.size.toLong(),
            message = if (takes.size >= MIN_TAKES) "Listo para terminar, o sigue para afinarla." else "Bien. Otra vez.",
            similarity = similarity,
        )
    }

    override suspend fun finishEnrollment(): EnrollmentResult = work {
        if (takes.size < MIN_TAKES) {
            throw SpeakerFlutterError("too_few", "Hacen falta al menos $MIN_TAKES grabaciones.")
        }
        val profile = SpeakerEmbedder.average(takes)
        val consistency = takes.map { SpeakerEmbedder.cosine(it, profile).toDouble() }.average()
        store.save(profile)
        takes.clear()
        EnrollmentResult(consistency = consistency)
    }

    override fun cancelEnrollment() {
        takes.clear()
    }

    override fun deleteProfile() {
        takes.clear()
        store.delete()
    }

    override suspend fun testVoice(): Double = work {
        val profile = store.load()
            ?: throw SpeakerFlutterError("not_enrolled", "Todavía no hay una voz registrada.")
        val speech = SpeechTrim.trim(record())
        if (speech.size < MIN_SPEECH_SAMPLES) {
            throw SpeakerFlutterError("no_speech", "No te he oído bien. Prueba otra vez.")
        }
        SpeakerEmbedder.cosine(embedder().embed(speech), profile).toDouble()
    }

    override suspend fun modelCheck(): Double? = work {
        if (FIXTURE !in context.assets.list("").orEmpty()) {
            return@work null
        }
        val fixture = JSONObject(context.assets.open(FIXTURE).use { it.readBytes().decodeToString() })
        val rawSamples = fixture.getJSONArray("samples")
        val samples = ShortArray(rawSamples.length()) { rawSamples.getInt(it).toShort() }
        val rawEmbedding = fixture.getJSONArray("embedding")
        val expected = FloatArray(rawEmbedding.length()) { rawEmbedding.getDouble(it).toFloat() }
        SpeakerEmbedder.cosine(embedder().embed(samples), expected).toDouble()
    }

    override suspend fun verifyWake(): VoiceCheckResult? = work {
        val audio = WakeWordService.takeTriggerAudio() ?: return@work null
        val profile = store.load() ?: return@work null
        val speech = SpeechTrim.trim(audio)
        if (speech.size < MIN_SPEECH_SAMPLES) {
            return@work null
        }
        val score = SpeakerEmbedder.cosine(embedder().embed(speech), profile).toDouble()
        VoiceCheckResult(owner = score >= OWNER_THRESHOLD, score = score)
    }

    private suspend fun <T> work(block: suspend () -> T): T = withContext(Dispatchers.IO) {
        lock.withLock {
            try {
                block()
            } catch (error: SpeakerFlutterError) {
                throw error
            } catch (error: CancellationException) {
                throw error
            } catch (error: Throwable) {
                throw SpeakerFlutterError(
                    "speaker_failed",
                    "La huella de voz falló: ${error.message ?: error.javaClass.simpleName}",
                )
            }
        }
    }

    private fun embedder(): SpeakerEmbedder =
        embedder ?: SpeakerEmbedder(context).also { embedder = it }

    @SuppressLint("MissingPermission")
    private fun record(): ShortArray {
        if (context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            throw SpeakerFlutterError("no_permission", "Jarvis no tiene permiso de micrófono.")
        }
        WakeWordService.hold()
        try {
            Thread.sleep(MIC_HANDOVER_MS)
            val minimum = AudioRecord.getMinBufferSize(
                KaldiFbank.SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
            )
            val recorder = AudioRecord(
                MediaRecorder.AudioSource.VOICE_RECOGNITION,
                KaldiFbank.SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                maxOf(minimum, RECORD_SAMPLES * 2),
            )
            try {
                if (recorder.state != AudioRecord.STATE_INITIALIZED) {
                    throw SpeakerFlutterError("no_microphone", "No se pudo abrir el micrófono.")
                }
                recorder.startRecording()
                if (recorder.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
                    throw SpeakerFlutterError("microphone_busy", "Otra app está usando el micrófono.")
                }
                val samples = ShortArray(RECORD_SAMPLES)
                var offset = 0
                while (offset < samples.size) {
                    val read = recorder.read(samples, offset, samples.size - offset)
                    if (read <= 0) {
                        throw SpeakerFlutterError("microphone_stopped", "El micrófono dejó de entregar audio.")
                    }
                    offset += read
                }
                return samples
            } finally {
                recorder.release()
            }
        } finally {
            WakeWordService.release()
        }
    }

    companion object {
        const val MIN_TAKES = 10
        const val MAX_TAKES = 20
        const val OWNER_THRESHOLD = 0.5
        private const val CHECK_FROM_TAKES = 3
        private const val MIN_SIMILARITY = 0.3
        private const val RECORD_SAMPLES = KaldiFbank.SAMPLE_RATE * 2
        private const val MIN_SPEECH_SAMPLES = KaldiFbank.SAMPLE_RATE * 6 / 10
        private const val MIC_HANDOVER_MS = 300L
        private const val FIXTURE = "fbank_fixture.json"
    }
}
