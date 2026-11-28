package tf.trom.mindstorm.core

/**
 * Taie fluxul de la microfon în enunțuri, la pauze (detector de vorbire pe energie, pur, testabil pe JVM).
 * Folosit de Whisper „în direct": fiecare enunț se transcrie de îndată ce s-a terminat, deci textul apare
 * la o secundă-două după pauză, nu la sfârșitul ședinței.
 */
class Utterances(private val rate: Int = 16000) {
    class Cut(val samples: FloatArray, val startMs: Long)

    private val frameLen = rate / 50 // 20 ms
    private val frame = FloatArray(frameLen)
    private var inFrame = 0
    private var total = 0L // eșantioane primite

    private val preroll = ArrayDeque<FloatArray>() // ultimele 200 ms de liniște, ca să nu tăiem începutul cuvântului
    private var buf = FloatArray(rate * 10)
    private var len = 0
    private var active = false
    private var startSample = 0L
    private var silence = 0
    private var speech = 0
    private var floor = 0.003

    /** Adaugă eșantioane; întoarce enunțurile terminate. */
    fun feed(pcm: ShortArray, n: Int): List<Cut> {
        var out: ArrayList<Cut>? = null
        for (i in 0 until n) {
            frame[inFrame++] = pcm[i] / 32768f
            if (inFrame == frameLen) {
                inFrame = 0
                total += frameLen
                val c = onFrame()
                if (c != null) (out ?: ArrayList<Cut>().also { out = it }).add(c)
            }
        }
        return out ?: emptyList()
    }

    /** Ce s-a spus până acum în enunțul în curs (pentru text provizoriu), sau null dacă e prea scurt. */
    fun snapshot(): FloatArray? = if (active && len >= rate && speech >= MIN_SPEECH) buf.copyOf(len) else null

    /** Încheie enunțul în curs, dacă există. */
    fun flush(): Cut? = if (active) finish() else null

    private fun onFrame(): Cut? {
        var sum = 0.0
        for (v in frame) sum += v * v
        val rms = Math.sqrt(sum / frameLen)
        val loud = rms > maxOf(0.012, floor * 3)
        if (!active) {
            if (!loud) {
                floor = (floor * 0.95 + rms * 0.05).coerceIn(0.001, 0.05)
                preroll.addLast(frame.copyOf())
                if (preroll.size > PREROLL) preroll.removeFirst()
                return null
            }
            active = true
            len = 0
            speech = 0
            silence = 0
            startSample = total - frameLen - preroll.size.toLong() * frameLen
            for (f in preroll) append(f)
            preroll.clear()
        }
        append(frame)
        if (loud) {
            speech++
            silence = 0
        } else {
            silence++
        }
        val sec = len.toDouble() / rate
        val cut = silence >= END_SILENCE || (sec >= SOFT_AT && silence >= SOFT_SILENCE) || sec >= HARD_MAX
        return if (cut) finish() else null
    }

    private fun finish(): Cut? {
        val ok = speech >= MIN_SPEECH
        val cut = if (ok) Cut(buf.copyOf(len), startSample * 1000 / rate) else null
        active = false
        len = 0
        speech = 0
        silence = 0
        return cut
    }

    private fun append(f: FloatArray) {
        if (len + f.size > buf.size) buf = buf.copyOf(buf.size * 2)
        System.arraycopy(f, 0, buf, len, f.size)
        len += f.size
    }

    companion object {
        const val PREROLL = 10 // cadre de 20 ms
        const val END_SILENCE = 25 // 500 ms de pauză încheie enunțul
        const val SOFT_AT = 8.0 // după 8 s, o pauză scurtă e suficientă
        const val SOFT_SILENCE = 6
        const val HARD_MAX = 25.0 // fără pauze deloc: tăiem oricum
        const val MIN_SPEECH = 8 // cel puțin 160 ms de vorbire, altfel e zgomot
    }
}
