package tf.trom.mindstorm

/** Punte către whisper.cpp (MIT), compilată din `src/main/cpp`. Există doar pe arm64-v8a și x86_64. */
object WhisperLib {
    private val ok: Boolean by lazy {
        try {
            System.loadLibrary("mindwhisper")
            true
        } catch (e: Throwable) {
            false
        }
    }

    /** Biblioteca nativă s-a încărcat (altfel Whisper nu e disponibil pe acest telefon). */
    fun available(): Boolean = ok

    @JvmStatic external fun initModel(path: String): Long
    @JvmStatic external fun freeModel(ctx: Long)

    /** Transcrie 16 kHz mono float; întoarce numărul de segmente sau -1. */
    @JvmStatic external fun transcribe(ctx: Long, threads: Int, lang: String, audio: FloatArray): Int
    @JvmStatic external fun segmentText(ctx: Long, index: Int): String

    /** Începutul segmentului, în sutimi de secundă. */
    @JvmStatic external fun segmentStart(ctx: Long, index: Int): Long
}
