package com.bananeadincode.jarvis_in_flutter

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test

class AudioRingBufferTest {
    private fun shorts(vararg values: Int) = ShortArray(values.size) { values[it].toShort() }

    @Test
    fun guardaEnOrdenMientrasNoEstaLleno() {
        val buffer = AudioRingBuffer(5)
        buffer.write(shorts(1, 2))
        buffer.write(shorts(3))
        assertEquals(3, buffer.size)
        assertArrayEquals(shorts(1, 2, 3), buffer.snapshot())
    }

    @Test
    fun conservaSoloLasUltimasMuestras() {
        val buffer = AudioRingBuffer(4)
        buffer.write(shorts(1, 2, 3))
        buffer.write(shorts(4, 5, 6))
        assertEquals(4, buffer.size)
        assertArrayEquals(shorts(3, 4, 5, 6), buffer.snapshot())
    }

    @Test
    fun aceptaTrozosMasGrandesQueSuCapacidad() {
        val buffer = AudioRingBuffer(3)
        buffer.write(shorts(9))
        buffer.write(shorts(1, 2, 3, 4, 5))
        assertArrayEquals(shorts(3, 4, 5), buffer.snapshot())
    }

    @Test
    fun clearLoVacia() {
        val buffer = AudioRingBuffer(3)
        buffer.write(shorts(1, 2, 3))
        buffer.clear()
        assertEquals(0, buffer.size)
        assertArrayEquals(ShortArray(0), buffer.snapshot())
        buffer.write(shorts(7))
        assertArrayEquals(shorts(7), buffer.snapshot())
    }
}
