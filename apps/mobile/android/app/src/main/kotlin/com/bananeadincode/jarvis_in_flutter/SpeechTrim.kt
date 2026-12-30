package com.bananeadincode.jarvis_in_flutter

import kotlin.math.sqrt

object SpeechTrim {
    private const val WINDOW = 320
    private const val PADDING_WINDOWS = 8
    private const val RELATIVE_THRESHOLD = 0.15
    private const val MIN_RMS = 200.0

    fun trim(samples: ShortArray): ShortArray {
        val windows = samples.size / WINDOW
        if (windows == 0) {
            return ShortArray(0)
        }
        val energy = DoubleArray(windows) { window ->
            var sum = 0.0
            for (i in window * WINDOW until (window + 1) * WINDOW) {
                sum += samples[i].toDouble() * samples[i]
            }
            sqrt(sum / WINDOW)
        }
        val threshold = maxOf(energy.max() * RELATIVE_THRESHOLD, MIN_RMS)
        val first = energy.indexOfFirst { it >= threshold }
        if (first < 0) {
            return ShortArray(0)
        }
        val last = energy.indexOfLast { it >= threshold }
        val start = maxOf(0, first - PADDING_WINDOWS) * WINDOW
        val end = minOf(windows, last + 1 + PADDING_WINDOWS) * WINDOW
        return samples.copyOfRange(start, end)
    }
}
