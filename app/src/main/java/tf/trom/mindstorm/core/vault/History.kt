package tf.trom.mindstorm.core.vault

/** Diferența dintre două texte, pe linii. */
object LineDiff {
    /** ' ' = neschimbată, '-' = scoasă, '+' = adăugată. */
    fun lines(a: String, b: String): List<Pair<Char, String>> {
        val x = if (a.isEmpty()) emptyList() else a.split("\n")
        val y = if (b.isEmpty()) emptyList() else b.split("\n")
        var p = 0
        while (p < x.size && p < y.size && x[p] == y[p]) p++
        var q = 0
        while (q < x.size - p && q < y.size - p && x[x.size - 1 - q] == y[y.size - 1 - q]) q++
        val out = ArrayList<Pair<Char, String>>()
        for (i in 0 until p) out.add(' ' to x[i])
        out.addAll(middle(x.subList(p, x.size - q), y.subList(p, y.size - q)))
        for (i in x.size - q until x.size) out.add(' ' to x[i])
        return out
    }

    private fun middle(a: List<String>, b: List<String>): List<Pair<Char, String>> {
        if (a.isEmpty()) return b.map { '+' to it }
        if (b.isEmpty()) return a.map { '-' to it }
        val n = a.size
        val m = b.size
        if (n.toLong() * m > 2_000_000L) return a.map { '-' to it } + b.map { '+' to it }
        val w = m + 1
        val t = IntArray((n + 1) * w)
        for (i in n - 1 downTo 0) for (j in m - 1 downTo 0) {
            t[i * w + j] = if (a[i] == b[j]) t[(i + 1) * w + j + 1] + 1 else maxOf(t[(i + 1) * w + j], t[i * w + j + 1])
        }
        val out = ArrayList<Pair<Char, String>>()
        var i = 0
        var j = 0
        while (i < n && j < m) {
            when {
                a[i] == b[j] -> { out.add(' ' to a[i]); i++; j++ }
                t[(i + 1) * w + j] >= t[i * w + j + 1] -> { out.add('-' to a[i]); i++ }
                else -> { out.add('+' to b[j]); j++ }
            }
        }
        while (i < n) { out.add('-' to a[i]); i++ }
        while (j < m) { out.add('+' to b[j]); j++ }
        return out
    }

    /** (linii adăugate, linii scoase). */
    fun stat(d: List<Pair<Char, String>>): Pair<Int, Int> = d.count { it.first == '+' } to d.count { it.first == '-' }

    /** Păstrează liniile schimbate și [n] linii de context în jurul lor; golurile devin o linie „…” marcată cu '~'. */
    fun context(d: List<Pair<Char, String>>, n: Int = 2): List<Pair<Char, String>> {
        val keep = BooleanArray(d.size)
        for (i in d.indices) if (d[i].first != ' ') for (k in maxOf(0, i - n)..minOf(d.size - 1, i + n)) keep[k] = true
        val out = ArrayList<Pair<Char, String>>()
        var gap = false
        for (i in d.indices) {
            if (keep[i]) { out.add(d[i]); gap = false } else if (!gap) { out.add('~' to "…"); gap = true }
        }
        return out
    }
}

/** O versiune păstrată a unei note: `file` = calea fișierului ascuns, `stamp` = `2026-12-19T00-28`, `label` = etichetă (nu se curăță automat). */
data class Version(val file: String, val stamp: String, val label: String?) {
    val date: String get() = stamp.substringBefore('T')
    val time: String get() = stamp.substringAfter('T').replace('-', ':')
}

/** Scrieri și ștergeri de fișiere ascunse; platforma le aplică pe disc și în [Vault]. */
class Plan(val write: List<Pair<String, String>> = emptyList(), val delete: List<String> = emptyList()) {
    val isEmpty: Boolean get() = write.isEmpty() && delete.isEmpty()
    fun apply(v: Vault) { for ((p, t) in write) v.put(p, t); for (p in delete) v.remove(p) }
}

/**
 * Istoricul versiunilor, în fișiere ascunse `.history/<cale fără .md>/<stamp>[~etichetă].md`.
 * Se păstrează starea de DINAINTE de o salvare (nu se face instantaneu mai des de câteva minute),
 * iar la ștergerea unei note se păstrează ultima ei variantă.
 */
object History {
    const val ROOT = ".history/"
    private val stampRe = Regex("""^\d{4}-\d{2}-\d{2}T\d{2}-\d{2}$""")

    fun dir(path: String): String = ROOT + path.removeSuffix(".md") + "/"
    fun stamp(today: String, time: String): String = today + "T" + time.take(5).replace(':', '-')
    fun slug(label: String): String = label.trim().lowercase().replace(Regex("""[^\p{L}\p{N}]+"""), "-").trim('-').take(30)

    fun file(path: String, stamp: String, label: String? = null): String {
        val s = label?.let { slug(it) }.orEmpty()
        return dir(path) + stamp + (if (s.isEmpty()) "" else "~$s") + ".md"
    }

    /** Nota căreia îi aparține un fișier de istoric. */
    fun notePath(file: String): String? {
        if (!file.startsWith(ROOT)) return null
        val rest = file.removePrefix(ROOT)
        val i = rest.lastIndexOf('/')
        return if (i <= 0) null else rest.substring(0, i) + ".md"
    }

    /** Versiunile unei note, cele mai noi întâi (fără versiunea curentă). */
    fun versions(v: Vault, path: String): List<Version> {
        val d = dir(path)
        return v.hidden(d).filter { !it.removePrefix(d).contains('/') }.mapNotNull { f ->
            val name = f.removePrefix(d).removeSuffix(".md")
            val st = name.substringBefore('~')
            if (!stampRe.matches(st)) null else Version(f, st, name.substringAfter('~', "").ifEmpty { null })
        }.sortedWith(compareByDescending<Version> { it.stamp }.thenByDescending { it.file })
    }

    private fun minutes(st: String): Int = st.substringAfter('T').let { it.substringBefore('-').toInt() * 60 + it.substringAfter('-').toInt() }
    private fun near(a: String, b: String, window: Int): Boolean = a.substringBefore('T') == b.substringBefore('T') && Math.abs(minutes(a) - minutes(b)) <= window

    /** Ce se păstrează la salvarea unei note: starea veche, dacă s-a schimbat și nu e prea aproape de ultimul instantaneu. */
    fun onSave(v: Vault, path: String, old: String?, new: String, today: String, time: String, window: Int = 5, keep: Int = 60): Plan {
        if (!path.endsWith(".md") || path.startsWith(".") || old == null || old == new || old.isBlank()) return Plan()
        val vs = versions(v, path)
        // text criptat în plus: versiunile vechi ar conține textul în clar, deci se șterg
        if (Crypt.count(new) > Crypt.count(old)) return Plan(delete = vs.map { it.file })
        val last = vs.firstOrNull()
        if (last != null && v.text(last.file) == old) return Plan()
        val st = stamp(today, time)
        if (last != null && last.label == null && near(last.stamp, st, window)) return Plan()
        val f = file(path, st)
        return Plan(listOf(f to old), prune((vs + Version(f, st, null)).distinctBy { it.file }, keep))
    }

    /** Versiunea finală a unei note care urmează să fie ștearsă. */
    fun onDelete(v: Vault, path: String, today: String, time: String): Plan {
        val t = v.text(path) ?: return Plan()
        if (!path.endsWith(".md") || path.startsWith(".") || t.isEmpty()) return Plan()
        val last = versions(v, path).firstOrNull()
        if (last != null && last.label == "deleted" && v.text(last.file) == t) return Plan()
        return Plan(listOf(file(path, stamp(today, time), "deleted") to t))
    }

    /** Istoricul se mută odată cu nota. */
    fun onRename(v: Vault, old: String, new: String): Plan {
        val vs = versions(v, old)
        if (vs.isEmpty() || old == new) return Plan()
        val w = vs.map { x -> dir(new) + x.file.removePrefix(dir(old)) to (v.text(x.file) ?: "") }
        return Plan(w, vs.map { it.file })
    }

    /** Fișierele de șters: cele fără etichetă peste cele mai noi [keep], iar cele mai vechi de 7 zile câte una pe zi. */
    fun prune(vs: List<Version>, keep: Int = 60): List<String> {
        val unl = vs.filter { it.label == null }.sortedByDescending { it.stamp }
        if (unl.isEmpty()) return emptyList()
        val del = ArrayList<String>()
        val cutoff = Dates.shift(unl.first().date, -7)
        val seen = HashSet<String>()
        val kept = ArrayList<Version>()
        for (x in unl) {
            if (x.date < cutoff && !seen.add(x.date)) del.add(x.file) else kept.add(x)
        }
        for (x in kept.drop(keep)) del.add(x.file)
        return del
    }

    /** Notele care nu mai există dar au istoric, cu ultima lor versiune; cele mai recente întâi. */
    fun deleted(v: Vault): List<Pair<String, Version>> {
        val seen = LinkedHashSet<String>()
        for (f in v.hidden(ROOT)) notePath(f)?.let { if (v.text(it) == null) seen.add(it) }
        return seen.mapNotNull { p -> versions(v, p).firstOrNull()?.let { p to it } }.sortedByDescending { it.second.stamp }
    }

    /** Raportul cu versiunile unei note și cât diferă fiecare de varianta curentă. */
    fun report(v: Vault, path: String, current: String): Report {
        val vs = versions(v, path)
        if (vs.isEmpty()) return Report("@c_hist_list", listOf(RB.H("@t_hist_none")))
        val items = vs.map { x ->
            val (a, r) = LineDiff.stat(LineDiff.lines(v.text(x.file) ?: "", current))
            RItem(x.date + " " + x.time + (x.label?.let { " · $it" } ?: ""), null, "@t_hist_delta|$a|$r", Act("act_hist_diff", mapOf("path" to path, "file" to x.file)))
        }
        return Report("@c_hist_list", listOf(RB.H("@t_hist_versions|${vs.size}"), RB.L(items)))
    }
}
