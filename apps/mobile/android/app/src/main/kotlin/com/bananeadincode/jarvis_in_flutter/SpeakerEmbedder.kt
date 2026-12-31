package com.bananeadincode.jarvis_in_flutter

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Context
import java.io.Closeable
import java.nio.FloatBuffer
import kotlin.math.sqrt

class SpeakerEmbedder(context: Context) : Closeable {
    private val environment = OrtEnvironment.getEnvironment().apply {
        runCatching { setTelemetry(false) }
    }
    private val session = environment.createSession(
        context.assets.open(MODEL).use { it.readBytes() },
        OrtSession.SessionOptions(),
    )

    fun embed(samples: ShortArray): FloatArray {
        val features = KaldiFbank.normalized(samples)
        require(features.size >= MIN_FRAMES) { "Audio demasiado corto para la huella de voz" }
        val flat = FloatBuffer.allocate(features.size * KaldiFbank.MEL_BINS)
        features.forEach(flat::put)
        flat.rewind()
        val shape = longArrayOf(1, features.size.toLong(), KaldiFbank.MEL_BINS.toLong())
        return OnnxTensor.createTensor(environment, flat, shape).use { input ->
            session.run(mapOf(INPUT to input)).use { result ->
                @Suppress("UNCHECKED_CAST")
                normalize((result[0].value as Array<FloatArray>)[0])
            }
        }
    }

    override fun close() {
        session.close()
    }

    companion object {
        const val EMBEDDING_SIZE = 256
        const val MIN_FRAMES = 50
        private const val MODEL = "speaker/speaker_embedding.onnx"
        private const val INPUT = "feats"

        fun cosine(a: FloatArray, b: FloatArray): Float {
            require(a.size == b.size)
            var dot = 0.0
            var normA = 0.0
            var normB = 0.0
            for (i in a.indices) {
                dot += a[i] * b[i]
                normA += a[i] * a[i]
                normB += b[i] * b[i]
            }
            return if (normA == 0.0 || normB == 0.0) 0f else (dot / sqrt(normA * normB)).toFloat()
        }

        fun average(embeddings: List<FloatArray>): FloatArray {
            require(embeddings.isNotEmpty())
            val sum = FloatArray(embeddings.first().size)
            embeddings.forEach { embedding -> embedding.forEachIndexed { i, value -> sum[i] += value } }
            return normalize(sum)
        }

        private fun normalize(values: FloatArray): FloatArray {
            val norm = sqrt(values.sumOf { it.toDouble() * it }).toFloat()
            return if (norm == 0f) values else FloatArray(values.size) { values[it] / norm }
        }
    }
}
