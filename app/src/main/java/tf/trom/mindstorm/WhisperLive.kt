package tf.trom.mindstorm

import java.io.File
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.atomic.AtomicInteger

/**
 * Whisper „în direct": enunțurile (tăiate la pauze de [tf.trom.mindstorm.core.Utterances]) se transcriu pe un
 * fir separat, imediat ce sunt gata, deci microfonul nu se blochează niciodată. Între pauze se poate cere și
 * un text provizoriu, dar numai dacă decodorul e liber (nu se adună restanțe).
 */
class WhisperLive(
    modelFile: File,
    private val code: String,
    private val onFinal: (text: String, startMs: Long) -> Unit,
    private val onPartial: (text: String) -> Unit,
) {
    private class Job(val audio: FloatArray, val startMs: Long, val partial: Boolean, val epoch: Int)

    private val ctx: Long = WhisperLib.initModel(modelFile.absolutePath)
    private val queue = LinkedBlockingQueue<Job>()
    private val busy = AtomicInteger(0) // lucrări puse în coadă sau în lucru
    @Volatile private var epoch = 0
    @Volatile private var done = 0
    @Volatile private var submitted = 0
    private val threads = (Runtime.getRuntime().availableProcessors() - 2).coerceIn(2, 4)
    private val poison = Job(FloatArray(0), 0, false, -1)
    private val worker = Thread({ loop() }, "mindstorm-whisper")

    val ok: Boolean get() = ctx != 0L

    fun start() = worker.start()

    /** Decodorul nu are nimic de făcut: se poate cere un text provizoriu. */
    fun idle(): Boolean = busy.get() == 0

    fun submitFinal(audio: FloatArray, startMs: Long) {
        epoch++
        submitted++
        busy.incrementAndGet()
        queue.add(Job(audio, startMs, false, epoch))
    }

    fun submitPartial(audio: FloatArray) {
        if (!idle()) return
        busy.incrementAndGet()
        queue.add(Job(audio, 0, true, epoch))
    }

    /** Așteaptă sfârșitul coadei de enunțuri, raportând progresul (0..100). */
    fun finish(progress: (Int) -> Unit) {
        queue.add(poison)
        while (worker.isAlive) {
            worker.join(300)
            progress(if (submitted == 0) 100 else (done * 100 / submitted).coerceIn(0, 99))
        }
        WhisperLib.freeModel(ctx)
    }

    private fun loop() {
        while (true) {
            val job = queue.take()
            if (job === poison) return
            try {
                run(job)
            } catch (e: Throwable) {
                // un enunț pierdut nu oprește ședința
            } finally {
                if (!job.partial) done++
                busy.decrementAndGet()
            }
        }
    }

    private fun run(job: Job) {
        // Whisper cere cel puțin o secundă de audio: completăm cu liniște.
        val audio = if (job.audio.size < 16000) job.audio.copyOf(16000) else job.audio
        val n = WhisperLib.transcribe(ctx, threads, code, audio, true)
        if (n <= 0) return
        val sb = StringBuilder()
        for (i in 0 until n) {
            val t = WhisperLib.segmentText(ctx, i).trim()
            if (t.isEmpty() || noise.matches(t)) continue
            if (sb.isNotEmpty()) sb.append(' ')
            sb.append(t)
        }
        val text = sb.toString()
        if (job.partial) {
            // textul provizoriu al unui enunț deja încheiat nu mai are rost
            if (job.epoch == epoch) onPartial(text)
        } else if (text.isNotBlank()) {
            onFinal(text, job.startMs)
            if (busy.get() <= 1) onPartial("") // coada s-a golit: textul provizoriu nu mai are rost
        }
    }

    private companion object {
        val noise = Regex("^[\\[(*♪].*[\\])*♪]$")
    }
}
