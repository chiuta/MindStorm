package tf.trom.mindstorm.core

import java.io.Closeable
import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Scriitor WAV PCM 16-bit mono; antetul se completează la închidere. */
class WavWriter(file: File, private val sampleRate: Int = 16000) : Closeable {
    private val raf = RandomAccessFile(file, "rw")
    private var dataBytes = 0L
    private var closed = false

    init {
        raf.setLength(0)
        raf.write(ByteArray(HEADER))
    }

    fun write(samples: ShortArray, len: Int) {
        val b = ByteBuffer.allocate(len * 2).order(ByteOrder.LITTLE_ENDIAN)
        for (i in 0 until len) b.putShort(samples[i])
        raf.write(b.array())
        dataBytes += len * 2L
    }

    override fun close() {
        if (closed) return
        closed = true
        raf.seek(0)
        raf.write(header(dataBytes, sampleRate))
        raf.close()
    }

    companion object {
        const val HEADER = 44

        fun header(dataBytes: Long, sampleRate: Int): ByteArray {
            val b = ByteBuffer.allocate(HEADER).order(ByteOrder.LITTLE_ENDIAN)
            b.put("RIFF".toByteArray(Charsets.US_ASCII))
            b.putInt((36 + dataBytes).toInt())
            b.put("WAVE".toByteArray(Charsets.US_ASCII))
            b.put("fmt ".toByteArray(Charsets.US_ASCII))
            b.putInt(16)
            b.putShort(1) // PCM
            b.putShort(1) // mono
            b.putInt(sampleRate)
            b.putInt(sampleRate * 2) // byte rate
            b.putShort(2) // block align
            b.putShort(16) // bits
            b.put("data".toByteArray(Charsets.US_ASCII))
            b.putInt(dataBytes.toInt())
            return b.array()
        }
    }
}

/** Citește eșantioane dintr-un WAV 16-bit mono produs de [WavWriter]. */
class WavReader(file: File) : Closeable {
    private val raf = RandomAccessFile(file, "r")
    val totalSamples: Long = ((raf.length() - WavWriter.HEADER).coerceAtLeast(0)) / 2

    init {
        raf.seek(WavWriter.HEADER.toLong())
    }

    /** Citește până la [out].size eșantioane; întoarce numărul citit (0 la sfârșit). */
    fun read(out: ShortArray): Int {
        val bytes = ByteArray(out.size * 2)
        val n = raf.read(bytes)
        if (n <= 0) return 0
        val count = n / 2
        val bb = ByteBuffer.wrap(bytes, 0, count * 2).order(ByteOrder.LITTLE_ENDIAN)
        for (i in 0 until count) out[i] = bb.short
        return count
    }

    override fun close() = raf.close()
}
