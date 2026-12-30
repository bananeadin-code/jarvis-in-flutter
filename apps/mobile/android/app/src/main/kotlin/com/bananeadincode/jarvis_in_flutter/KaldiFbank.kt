package com.bananeadincode.jarvis_in_flutter

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

object KaldiFbank {
    const val SAMPLE_RATE = 16_000
    const val MEL_BINS = 80
    private const val FRAME_LENGTH = 400
    private const val FRAME_SHIFT = 160
    private const val FFT_SIZE = 512
    private const val SPECTRUM_BINS = FFT_SIZE / 2
    private const val PREEMPHASIS = 0.97
    private const val LOW_FREQUENCY = 20.0
    private const val FLOOR = 1.1920928955078125e-7

    private val window = DoubleArray(FRAME_LENGTH) { n ->
        0.54 - 0.46 * cos(2 * PI * n / (FRAME_LENGTH - 1))
    }
    private val banks = melBanks()
    private val cosines = DoubleArray(FFT_SIZE / 2) { cos(-2 * PI * it / FFT_SIZE) }
    private val sines = DoubleArray(FFT_SIZE / 2) { sin(-2 * PI * it / FFT_SIZE) }

    fun frameCount(samples: Int): Int =
        if (samples < FRAME_LENGTH) 0 else 1 + (samples - FRAME_LENGTH) / FRAME_SHIFT

    fun compute(samples: ShortArray): Array<FloatArray> {
        val real = DoubleArray(FFT_SIZE)
        val imaginary = DoubleArray(FFT_SIZE)
        val power = DoubleArray(SPECTRUM_BINS)
        return Array(frameCount(samples.size)) { frame ->
            val start = frame * FRAME_SHIFT
            var mean = 0.0
            for (i in 0 until FRAME_LENGTH) {
                mean += samples[start + i]
            }
            mean /= FRAME_LENGTH
            for (i in 0 until FRAME_LENGTH) {
                val current = samples[start + i] - mean
                val previous = samples[start + max(i - 1, 0)] - mean
                real[i] = (current - PREEMPHASIS * previous) * window[i]
            }
            real.fill(0.0, FRAME_LENGTH, FFT_SIZE)
            imaginary.fill(0.0)
            fft(real, imaginary)
            for (k in 0 until SPECTRUM_BINS) {
                power[k] = real[k] * real[k] + imaginary[k] * imaginary[k]
            }
            FloatArray(MEL_BINS) { bin ->
                val weights = banks[bin]
                var energy = 0.0
                for (k in 0 until SPECTRUM_BINS) {
                    energy += weights[k] * power[k]
                }
                ln(max(energy, FLOOR)).toFloat()
            }
        }
    }

    fun normalized(samples: ShortArray): Array<FloatArray> {
        val features = compute(samples)
        if (features.isEmpty()) {
            return features
        }
        val means = DoubleArray(MEL_BINS)
        features.forEach { frame -> frame.forEachIndexed { bin, value -> means[bin] += value.toDouble() } }
        for (bin in 0 until MEL_BINS) {
            means[bin] /= features.size
        }
        features.forEach { frame ->
            for (bin in 0 until MEL_BINS) {
                frame[bin] = (frame[bin] - means[bin]).toFloat()
            }
        }
        return features
    }

    private fun mel(frequency: Double): Double = 1127.0 * ln(1.0 + frequency / 700.0)

    private fun melBanks(): Array<DoubleArray> {
        val binWidth = SAMPLE_RATE.toDouble() / FFT_SIZE
        val low = mel(LOW_FREQUENCY)
        val high = mel(SAMPLE_RATE / 2.0)
        val delta = (high - low) / (MEL_BINS + 1)
        return Array(MEL_BINS) { bin ->
            val left = low + bin * delta
            val center = left + delta
            val right = center + delta
            DoubleArray(SPECTRUM_BINS) { k ->
                val value = mel(binWidth * k)
                val up = (value - left) / (center - left)
                val down = (right - value) / (right - center)
                max(0.0, min(up, down))
            }
        }
    }

    private fun fft(real: DoubleArray, imaginary: DoubleArray) {
        val size = real.size
        var j = 0
        for (i in 1 until size) {
            var bit = size shr 1
            while (j and bit != 0) {
                j = j xor bit
                bit = bit shr 1
            }
            j = j xor bit
            if (i < j) {
                real[i] = real[j].also { real[j] = real[i] }
                imaginary[i] = imaginary[j].also { imaginary[j] = imaginary[i] }
            }
        }
        var length = 2
        while (length <= size) {
            val half = length / 2
            val step = size / length
            for (start in 0 until size step length) {
                for (k in 0 until half) {
                    val wr = cosines[k * step]
                    val wi = sines[k * step]
                    val a = start + k
                    val b = a + half
                    val tr = real[b] * wr - imaginary[b] * wi
                    val ti = real[b] * wi + imaginary[b] * wr
                    real[b] = real[a] - tr
                    imaginary[b] = imaginary[a] - ti
                    real[a] += tr
                    imaginary[a] += ti
                }
            }
            length *= 2
        }
    }
}
