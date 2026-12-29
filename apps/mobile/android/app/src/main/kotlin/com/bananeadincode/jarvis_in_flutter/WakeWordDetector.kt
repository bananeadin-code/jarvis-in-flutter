package com.bananeadincode.jarvis_in_flutter

import android.content.Context
import java.io.Closeable
import java.nio.ByteBuffer
import java.nio.ByteOrder
import org.tensorflow.lite.Interpreter

class WakeWordDetector(context: Context, val model: String) : Closeable {
    private val melspectrogram = Interpreter(load(context, "$FOLDER/melspectrogram.tflite"))
    private val embedding = Interpreter(load(context, "$FOLDER/embedding_model.tflite"))
    private val classifier = Interpreter(load(context, "$FOLDER/$model"))
    private val windowFrames = classifier.getInputTensor(0).shape()[1]
    private val raw = ShortArray(CHUNK + OVERLAP)
    private val melFrames = ArrayDeque<FloatArray>()
    private val features = ArrayDeque<FloatArray>()
    private val melInput = buffer(CHUNK + OVERLAP)
    private val melOutput: ByteBuffer
    private val embeddingInput = buffer(EMBEDDING_FRAMES * MEL_BINS)
    private val embeddingOutput = buffer(EMBEDDING_SIZE)
    private val classifierInput: ByteBuffer
    private val classifierOutput = buffer(1)
    private var scored = 0

    init {
        melspectrogram.resizeInput(0, intArrayOf(1, CHUNK + OVERLAP))
        melspectrogram.allocateTensors()
        melOutput = buffer(melspectrogram.getOutputTensor(0).numElements())
        classifierInput = buffer(windowFrames * EMBEDDING_SIZE)
        repeat(EMBEDDING_FRAMES) { melFrames.addLast(FloatArray(MEL_BINS) { 1f }) }
    }

    fun process(chunk: ShortArray): Float {
        require(chunk.size == CHUNK)
        System.arraycopy(raw, CHUNK, raw, 0, OVERLAP)
        System.arraycopy(chunk, 0, raw, OVERLAP, CHUNK)
        addMelFrames()
        addEmbedding()
        if (features.size < windowFrames) {
            return 0f
        }
        classifierInput.rewind()
        features.forEach { frame -> frame.forEach(classifierInput::putFloat) }
        classifierInput.rewind()
        classifierOutput.rewind()
        classifier.run(classifierInput, classifierOutput)
        classifierOutput.rewind()
        val score = classifierOutput.float
        scored++
        return if (scored <= WARMUP_SCORES) 0f else score
    }

    override fun close() {
        melspectrogram.close()
        embedding.close()
        classifier.close()
    }

    private fun addMelFrames() {
        melInput.rewind()
        raw.forEach { melInput.putFloat(it.toFloat()) }
        melInput.rewind()
        melOutput.rewind()
        melspectrogram.run(melInput, melOutput)
        melOutput.rewind()
        val frames = melOutput.remaining() / 4 / MEL_BINS
        repeat(frames) {
            melFrames.addLast(FloatArray(MEL_BINS) { melOutput.float / 10f + 2f })
        }
        while (melFrames.size > MAX_MEL_FRAMES) {
            melFrames.removeFirst()
        }
    }

    private fun addEmbedding() {
        embeddingInput.rewind()
        for (index in melFrames.size - EMBEDDING_FRAMES until melFrames.size) {
            melFrames[index].forEach(embeddingInput::putFloat)
        }
        embeddingInput.rewind()
        embeddingOutput.rewind()
        embedding.run(embeddingInput, embeddingOutput)
        embeddingOutput.rewind()
        features.addLast(FloatArray(EMBEDDING_SIZE) { embeddingOutput.float })
        while (features.size > windowFrames) {
            features.removeFirst()
        }
    }

    companion object {
        const val SAMPLE_RATE = 16_000
        const val CHUNK = 1280
        private const val OVERLAP = 480
        private const val MEL_BINS = 32
        private const val EMBEDDING_FRAMES = 76
        private const val EMBEDDING_SIZE = 96
        private const val MAX_MEL_FRAMES = 970
        private const val WARMUP_SCORES = 5
        private const val FOLDER = "wakeword"
        private const val PREFERRED = "jarvis.tflite"
        private const val FALLBACK = "hey_jarvis_v0.1.tflite"

        fun modelFor(context: Context): String {
            val available = context.assets.list(FOLDER).orEmpty()
            return if (PREFERRED in available) PREFERRED else FALLBACK
        }

        private fun buffer(floats: Int): ByteBuffer =
            ByteBuffer.allocateDirect(floats * 4).order(ByteOrder.nativeOrder())

        private fun load(context: Context, path: String): ByteBuffer {
            val bytes = context.assets.open(path).use { it.readBytes() }
            return ByteBuffer.allocateDirect(bytes.size).order(ByteOrder.nativeOrder()).apply {
                put(bytes)
                rewind()
            }
        }
    }
}
