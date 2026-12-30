package com.bananeadincode.jarvis_in_flutter

import kotlin.math.PI
import kotlin.math.sin
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test

class SpeechTrimTest {
    private fun silence(samples: Int) = ShortArray(samples)

    private fun tone(samples: Int) = ShortArray(samples) {
        (8000 * sin(2 * PI * 300 * it / 16_000)).toInt().toShort()
    }

    @Test
    fun quitaElSilencioYDejaUnMargen() {
        val audio = silence(16_000) + tone(8_000) + silence(8_000)
        val trimmed = SpeechTrim.trim(audio)
        assertEquals(8_000 + 2 * 8 * 320, trimmed.size)
        assertEquals(0.toShort(), trimmed.first())
    }

    @Test
    fun devuelveVacioSiSoloHaySilencioOEsMuyCorto() {
        assertEquals(0, SpeechTrim.trim(silence(32_000)).size)
        assertEquals(0, SpeechTrim.trim(tone(100)).size)
    }

    @Test
    fun noRecortaElRuidoDebilPorDebajoDelMinimo() {
        val quiet = ShortArray(16_000) { if (it % 2 == 0) 50 else -50 }
        assertEquals(0, SpeechTrim.trim(quiet).size)
    }

    @Test
    fun laHuellaSeConvierteEnBytesYVuelveIgual() {
        val embedding = floatArrayOf(0.25f, -1.5f, 3.0e-7f, 0f)
        val bytes = VoiceProfileStore.encode(embedding)
        assertEquals(16, bytes.size)
        assertArrayEquals(embedding, VoiceProfileStore.decode(bytes), 0f)
    }
}
