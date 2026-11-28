package tf.trom.mindstorm

/** Punte către whisper.cpp (MIT), compilată din `src/main/cpp`. Există doar pe arm64-v8a și x86_64. */
object WhisperLib {
    /**
     * Biblioteca arm64 e compilată cu dotprod + fp16 (ARMv8.2): pe un procesor mai vechi ar muri cu SIGILL,
     * deci verificăm /proc/cpuinfo înainte s-o încărcăm. Dacă nu putem citi, nu riscăm.
     */
    private fun cpuOk(): Boolean {
        if (android.os.Build.SUPPORTED_ABIS.firstOrNull() != "arm64-v8a") return true
        return try {
            val f = java.io.File("/proc/cpuinfo").readText()
            f.contains("asimddp") && (f.contains("asimdhp") || f.contains("fphp"))
        } catch (e: Throwable) {
            false
        }
    }

    private val ok: Boolean by lazy {
        try {
            if (!cpuOk()) return@lazy false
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

    /**
     * Transcrie 16 kHz mono float; întoarce numărul de segmente sau -1.
     * [mode]: 0 normal (greedy), 1 enunț scurt în direct (context audio redus), 2 calitate maximă (beam search).
     */
    @JvmStatic external fun transcribe(ctx: Long, threads: Int, lang: String, audio: FloatArray, mode: Int): Int
    @JvmStatic external fun segmentText(ctx: Long, index: Int): String

    /** Începutul segmentului, în sutimi de secundă. */
    @JvmStatic external fun segmentStart(ctx: Long, index: Int): Long

    /** Sfârșitul segmentului, în sutimi de secundă. */
    @JvmStatic external fun segmentEnd(ctx: Long, index: Int): Long
}
