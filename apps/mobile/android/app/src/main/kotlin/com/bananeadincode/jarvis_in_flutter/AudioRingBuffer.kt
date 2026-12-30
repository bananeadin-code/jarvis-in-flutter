package com.bananeadincode.jarvis_in_flutter

class AudioRingBuffer(val capacity: Int) {
    private val samples = ShortArray(capacity)
    private var next = 0

    var size = 0
        private set

    init {
        require(capacity > 0)
    }

    fun write(chunk: ShortArray) {
        val start = maxOf(0, chunk.size - capacity)
        for (i in start until chunk.size) {
            samples[next] = chunk[i]
            next = (next + 1) % capacity
        }
        size = minOf(capacity, size + chunk.size - start)
    }

    fun snapshot(): ShortArray {
        val result = ShortArray(size)
        val first = (next - size + capacity) % capacity
        for (i in 0 until size) {
            result[i] = samples[(first + i) % capacity]
        }
        return result
    }

    fun clear() {
        samples.fill(0)
        next = 0
        size = 0
    }
}
