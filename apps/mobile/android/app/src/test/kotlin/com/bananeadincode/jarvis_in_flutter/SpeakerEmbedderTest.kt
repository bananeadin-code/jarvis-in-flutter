package com.bananeadincode.jarvis_in_flutter

import org.junit.Assert.assertEquals
import org.junit.Test

class SpeakerEmbedderTest {
    @Test
    fun elCosenoMideElParecidoSinImportarLaEscala() {
        val a = floatArrayOf(1f, 2f, 3f)
        assertEquals(1f, SpeakerEmbedder.cosine(a, floatArrayOf(2f, 4f, 6f)), 1e-6f)
        assertEquals(-1f, SpeakerEmbedder.cosine(a, floatArrayOf(-1f, -2f, -3f)), 1e-6f)
        assertEquals(0f, SpeakerEmbedder.cosine(floatArrayOf(1f, 0f), floatArrayOf(0f, 1f)), 1e-6f)
        assertEquals(0f, SpeakerEmbedder.cosine(a, FloatArray(3)), 0f)
    }

    @Test
    fun elPromedioQuedaNormalizado() {
        val average = SpeakerEmbedder.average(listOf(floatArrayOf(1f, 0f), floatArrayOf(0f, 1f)))
        assertEquals(0.70710677f, average[0], 1e-6f)
        assertEquals(0.70710677f, average[1], 1e-6f)
        assertEquals(1f, SpeakerEmbedder.cosine(average, floatArrayOf(3f, 3f)), 1e-6f)
    }
}
