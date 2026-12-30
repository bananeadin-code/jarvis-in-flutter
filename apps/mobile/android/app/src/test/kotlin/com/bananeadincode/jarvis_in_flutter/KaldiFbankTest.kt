package com.bananeadincode.jarvis_in_flutter

import java.io.File
import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class KaldiFbankTest {
    private val fixture = File("../../test/fixtures/fbank_fixture.json").readText()
    private val samples = numbers("samples").map { it.toInt().toShort() }.toShortArray()

    @Test
    fun produceLasMismasTramasQueWeSpeaker() {
        val features = KaldiFbank.compute(samples)
        assertEquals(numbers("frames").single().toInt(), features.size)
        val expected = numbers("firstFrames").chunked(KaldiFbank.MEL_BINS)
        expected.forEachIndexed { frame, values ->
            values.forEachIndexed { bin, value ->
                assertClose(value, features[frame][bin].toDouble(), 2e-3)
            }
        }
        numbers("frameMeans").forEachIndexed { frame, value ->
            assertClose(value, features[frame].average(), 2e-3)
        }
    }

    @Test
    fun restaLaMediaDeCadaBanda() {
        val features = KaldiFbank.normalized(samples)
        for (bin in 0 until KaldiFbank.MEL_BINS) {
            assertClose(0.0, features.map { it[bin].toDouble() }.average(), 1e-4)
        }
    }

    @Test
    fun noDaTramasConMenosDeVeinticincoMilisegundos() {
        assertEquals(0, KaldiFbank.compute(ShortArray(399)).size)
        assertEquals(1, KaldiFbank.compute(ShortArray(400)).size)
        assertEquals(3, KaldiFbank.frameCount(720))
    }

    private fun assertClose(expected: Double, actual: Double, tolerance: Double) {
        assertTrue("esperado $expected, obtenido $actual", abs(expected - actual) <= tolerance)
    }

    private fun numbers(key: String): List<Double> {
        val start = fixture.indexOf("\"$key\":") + key.length + 3
        val value = fixture.substring(start).trimStart()
        val text = if (value.startsWith("[")) {
            var depth = 0
            val end = value.indexOfFirst { char ->
                if (char == '[') depth++
                if (char == ']') depth--
                depth == 0
            }
            value.substring(0, end + 1)
        } else {
            value.takeWhile { it != ',' && it != '}' }
        }
        return Regex("-?[0-9.]+(?:[eE]-?[0-9]+)?").findAll(text).map { it.value.toDouble() }.toList()
    }
}
