package tf.trom.mindstorm.core

/**
 * Trecerea de calitate maximă: textul decodat din nou (Whisper, beam search) înlocuiește notele
 * provizorii din direct, fără să piardă ce a făcut omul (importanță, fel, stea, vorbitor, note tastate sau corectate).
 */
object Refine {
    /** Un enunț nou: [startMs, endMs] absolut în ședință; importanța și felul vin din comenzi vocale sau auto-etichetă. */
    data class Fresh(val startMs: Long, val endMs: Long, val text: String, val importance: Importance?, val kind: Kind?)

    /** O notă provizorie aparține enunțului nou dacă e la cel mult atâta de intervalul lui. */
    const val MAX_GAP = 3000L

    /**
     * [cands]: notele provizorii din intervalul înregistrării. Rezultatul le înlocuiește pe toate.
     * Fiecare notă se alipește enunțului nou cel mai apropiat în timp; mai multe note provizorii într-un
     * enunț nou se contopesc (cu cea mai înaltă importanță); un enunț fără note provizorii devine notă nouă.
     */
    fun merge(cands: List<Note>, fresh: List<Fresh>, now: Long): List<Note> {
        if (fresh.isEmpty()) return cands
        val groups = fresh.map { ArrayList<Note>() }
        val out = ArrayList<Note>()
        for (n in cands) {
            var best = -1
            var bd = Long.MAX_VALUE
            for ((i, f) in fresh.withIndex()) {
                val d = maxOf(0L, f.startMs - n.atMs, n.atMs - f.endMs)
                if (d < bd) {
                    bd = d
                    best = i
                }
            }
            if (best >= 0 && bd <= MAX_GAP) groups[best] += n else out += n
        }
        for ((i, f) in fresh.withIndex()) {
            val g = groups[i].sortedBy { it.atMs }
            if (g.any { it.source == "edited" }) {
                out += g // textul corectat de om rămâne
                continue
            }
            if (g.isEmpty()) {
                out += Note(
                    id = Util.newId(), atMs = f.startMs, text = f.text, importance = f.importance ?: Importance.NONE,
                    kind = f.kind ?: Kind.NOTE, createdAt = now,
                )
                continue
            }
            val imp = (listOfNotNull(f.importance) + g.map { it.importance })
                .filter { it != Importance.NONE }.minByOrNull { it.rank } ?: Importance.NONE
            val kind = f.kind?.takeIf { it != Kind.NOTE } ?: g.map { it.kind }.firstOrNull { it != Kind.NOTE } ?: Kind.NOTE
            out += g.first().copy(
                atMs = f.startMs, text = f.text, importance = imp, kind = kind,
                tags = g.flatMap { it.tags }.distinct(), starred = g.any { it.starred },
            )
        }
        return out.sortedBy { it.atMs }
    }

    /**
     * Unde se taie un bloc lung de audio: începutul celei mai liniștite ferestre de 100 ms din ultimele
     * [tail] eșantioane, ca să nu tăiem un cuvânt. Întoarce numărul de eșantioane de procesat ([1, len]).
     */
    fun cutPoint(a: FloatArray, len: Int, tail: Int, rate: Int = 16000): Int {
        val win = rate / 10
        if (len <= tail + win) return len
        var best = len
        var bestE = Double.MAX_VALUE
        var i = len - tail
        while (i + win <= len) {
            var e = 0.0
            for (k in i until i + win step 8) e += a[k] * a[k]
            if (e < bestE) {
                bestE = e
                best = i + win / 2
            }
            i += win / 2
        }
        return best.coerceIn(1, len)
    }
}
