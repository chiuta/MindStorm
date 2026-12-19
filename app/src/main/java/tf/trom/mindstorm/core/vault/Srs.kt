package tf.trom.mindstorm.core.vault

/** Programarea unei cărți: data scadenței, intervalul în zile și „ease” (procente). */
data class SrsSched(val due: String, val interval: Int, val ease: Int)

/**
 * O carte de memorat. `line` = prima linie a grupului, `last` = linia cu comentariul de programare `<!--SR:!data,interval,ease-->`,
 * `idx` = numărul cărții în grup (`:::` și `??` dau două, fiecare cloze dă una).
 */
data class Flash(
    val path: String, val line: Int, val last: Int, val idx: Int, val kind: String,
    val front: String, val back: String, val sched: SrsSched?, val deck: String,
)

object Srs {
    private val cmt = Regex("""\s*<!--SR:([^>]*?)-->\s*$""")
    private val dateRe = Regex("""\d{4}-\d{2}-\d{2}""")
    private val clozeN = Regex("""\{\{c(\d+)::(.+?)(?:::(.*?))?}}""")
    private val hi = Regex("""==(.+?)==""")
    private val listMark = Regex("""^\s*(?:[-*+]|\d+[.)])\s+""")
    private val field = Regex("""[\[(][^\])\n]*::[^\])\n]*[\])]""")

    fun entries(line: String): List<SrsSched?> {
        val m = cmt.find(line) ?: return emptyList()
        return m.groupValues[1].split("!").filter { it.isNotEmpty() }.map { e ->
            val p = e.split(",")
            if (p.size == 3 && dateRe.matches(p[0])) SrsSched(p[0], p[1].toIntOrNull() ?: 0, p[2].toIntOrNull() ?: 250) else null
        }
    }

    fun strip(line: String): String = cmt.replace(line, "")

    /** Cărțile dintr-un text. Liniile din front matter și din blocuri de cod sunt ignorate. */
    fun parse(path: String, text: String, deck: String): List<Flash> {
        val lines = text.split("\n")
        val used = BooleanArray(lines.size)
        var fence = false
        val fm = Md.frontmatter(text).second
        for (i in lines.indices) {
            val t = lines[i].trimStart()
            if (i < fm) used[i] = true
            else if (t.startsWith("```") || t.startsWith("~~~")) { fence = !fence; used[i] = true }
            else if (fence) used[i] = true
        }
        val out = ArrayList<Flash>()
        for (i in lines.indices) {
            val m = lines[i].trim()
            if (used[i] || (m != "?" && m != "??") || i == 0 || used[i - 1] || lines[i - 1].isBlank()) continue
            if (i + 1 >= lines.size || lines[i + 1].isBlank() || used[i + 1]) continue
            var qs = i - 1
            while (qs > 0 && !used[qs - 1] && lines[qs - 1].isNotBlank()) qs--
            var ae = i + 1
            while (ae + 1 < lines.size && !used[ae + 1] && lines[ae + 1].isNotBlank() && lines[ae + 1].trim().let { it != "?" && it != "??" }) ae++
            val sch = entries(lines[ae])
            val q = lines.subList(qs, i).joinToString("\n")
            val a = (lines.subList(i + 1, ae) + strip(lines[ae])).joinToString("\n")
            for (k in qs..ae) used[k] = true
            out.add(Flash(path, qs, ae, 0, "multi", q, a, sch.getOrNull(0), deck))
            if (m == "??") out.add(Flash(path, qs, ae, 1, "multi", a, q, sch.getOrNull(1), deck))
        }
        for (i in lines.indices) {
            if (used[i] || lines[i].isBlank()) continue
            val sch = entries(lines[i])
            val l = strip(lines[i])
            val body = l.replace(listMark, "")
            if (clozeN.containsMatchIn(l)) {
                val ns = clozeN.findAll(l).map { it.groupValues[1].toInt() }.distinct().sorted().toList()
                for ((k, n) in ns.withIndex()) {
                    val front = clozeN.replace(body) { m -> if (m.groupValues[1].toInt() == n) "[" + m.groupValues[3].ifEmpty { "…" } + "]" else m.groupValues[2] }
                    val back = clozeN.replace(body) { m -> if (m.groupValues[1].toInt() == n) "**" + m.groupValues[2] + "**" else m.groupValues[2] }
                    out.add(Flash(path, i, i, k, "cloze", front, back, sch.getOrNull(k), deck))
                }
                continue
            }
            val probe = field.replace(body, "")
            if (probe.contains(":::") || probe.contains("::")) {
                val rev = probe.contains(":::")
                val sep = if (rev) ":::" else "::"
                val f = probe.substringBefore(sep).trim()
                val b = probe.substringAfter(sep).trim()
                if (f.isNotEmpty() && b.isNotEmpty()) {
                    out.add(Flash(path, i, i, 0, "single", f, b, sch.getOrNull(0), deck))
                    if (rev) out.add(Flash(path, i, i, 1, "single", b, f, sch.getOrNull(1), deck))
                    continue
                }
            }
            if (!l.trimStart().startsWith("#") && hi.containsMatchIn(l)) {
                val n = hi.findAll(body).count()
                for (k in 0 until n) {
                    var j = 0
                    val front = hi.replace(body) { m -> if (j++ == k) "[…]" else m.groupValues[1] }
                    j = 0
                    val back = hi.replace(body) { m -> if (j++ == k) "**" + m.groupValues[1] + "**" else m.groupValues[1] }
                    out.add(Flash(path, i, i, k, "cloze", front, back, sch.getOrNull(k), deck))
                }
            }
        }
        return out.sortedWith(compareBy({ it.line }, { it.idx }))
    }

    /** Pachetul unei note: cu eticheta `flashcards/nume` → „nume”; cu `flashcards` → primul dosar sau „default”; altfel nu are cărți. */
    fun deckOf(v: Vault, path: String): String? {
        val tags = v.info(path)?.tags ?: return null
        tags.firstOrNull { it.startsWith("flashcards/") }?.let { return it.removePrefix("flashcards/") }
        return if (tags.contains("flashcards")) path.substringBefore('/', "").ifEmpty { "default" } else null
    }

    /** Are nota eticheta `flashcards` (sau `flashcards/nume`)? */
    fun tagged(text: String): Boolean = Md.parse(text).tags.any { it == "flashcards" || it.startsWith("flashcards/") }

    fun cards(v: Vault, deck: String = ""): List<Flash> {
        val out = ArrayList<Flash>()
        for (p in v.paths) {
            val d = deckOf(v, p) ?: continue
            if (deck.isNotEmpty() && d != deck) continue
            out.addAll(parse(p, v.text(p) ?: "", d))
        }
        return out
    }

    fun decks(v: Vault): List<String> = v.paths.mapNotNull { deckOf(v, it) }.distinct().sorted()

    fun due(c: Flash, today: String): Boolean = c.sched != null && c.sched.due <= today

    /** Coada de azi: cărțile scadente (cele de reînvățat la sfârșit), apoi cele noi, cel mult [newLimit]. */
    fun queue(all: List<Flash>, today: String, newLimit: Int): List<Flash> {
        val dueL = all.filter { due(it, today) }.sortedWith(compareBy({ it.sched!!.due }, { if (it.sched!!.interval == 0) 1 else 0 }, { it.path }, { it.line }, { it.idx }))
        val newL = all.filter { it.sched == null }.sortedWith(compareBy({ it.path }, { it.line }, { it.idx })).take(newLimit)
        return dueL + newL
    }

    /** Programarea de după o notă: 0 = din nou, 1 = greu, 2 = bine, 3 = ușor. */
    fun next(s: SrsSched?, grade: Int, today: String): SrsSched {
        val ease0 = s?.ease ?: 250
        val iv = s?.interval ?: 0
        val hard = maxOf(1, Math.round(iv * 1.2).toInt())
        val good = maxOf(hard + 1, if (iv == 0) 1 else if (iv == 1) 3 else Math.round(iv * ease0 / 100.0).toInt())
        val easy = maxOf(good + 1, if (iv == 0) 4 else Math.round(iv * ease0 / 100.0 * 1.3).toInt())
        val (n, e) = when (grade) {
            0 -> 0 to maxOf(130, ease0 - 20)
            1 -> hard to maxOf(130, ease0 - 15)
            2 -> (if (iv == 0) 1 else good) to ease0
            else -> easy to ease0 + 15
        }
        return SrsSched(Dates.shift(today, n), n, e)
    }

    fun setSched(text: String, c: Flash, count: Int, s: SrsSched): String {
        val lines = text.split("\n").toMutableList()
        val cur = entries(lines[c.last]).toMutableList()
        while (cur.size < count) cur.add(null)
        cur[c.idx] = s
        lines[c.last] = strip(lines[c.last]) + " <!--SR:" + cur.joinToString("") { e -> e?.let { "!${it.due},${it.interval},${it.ease}" } ?: "!new" } + "-->"
        return lines.joinToString("\n")
    }

    fun resetAll(text: String): String = text.split("\n").joinToString("\n") { strip(it) }

    fun hash(s: String): String {
        var h = 0x811C9DC5.toInt()
        for (ch in s) h = (h xor ch.code) * 16777619
        return (h.toLong() and 0xFFFFFFFFL).toString(16).padStart(8, '0')
    }

    fun find(v: Vault, path: String, line: Int, idx: Int, h: String): Flash? {
        val d = deckOf(v, path) ?: return null
        return parse(path, v.text(path) ?: "", d).firstOrNull { it.line == line && it.idx == idx && hash(it.front) == h }
    }

    fun args(c: Flash, deck: String, newN: String): Map<String, String> =
        mapOf("path" to c.path, "line" to c.line.toString(), "idx" to c.idx.toString(), "h" to hash(c.front), "deck" to deck, "newcards" to newN)

    private fun counts(all: List<Flash>, today: String): String =
        "${all.size}|${all.count { it.sched == null }}|${all.count { due(it, today) }}|${all.count { (it.sched?.interval ?: 0) >= 21 }}"

    /** Prima carte a cozii: întrebarea și butonul „Arată răspunsul”. */
    fun review(v: Vault, deck: String, newLimit: Int, today: String): Report {
        val all = cards(v, deck)
        val q = queue(all, today, newLimit)
        if (q.isEmpty()) return Report("@c_srs_review", listOf(RB.H("@t_srs_done"), RB.H("@t_srs_totals|" + counts(all, today))))
        val c = q[0]
        val title = "@t_srs_title|${q.count { it.sched != null }}|${q.count { it.sched == null }}"
        return Report(title, listOf(
            RB.H(c.deck + " · " + Md.baseName(c.path)), RB.Mono(c.front),
            RB.L(listOf(RItem("@t_srs_show", act = Act("act_srs_show", args(c, deck, newLimit.toString()))))),
        ))
    }

    /** Aceeași carte, cu răspunsul și cele patru note (cu intervalul care ar rezulta). */
    fun answer(c: Flash, deck: String, newLimit: Int, today: String): Report {
        val a = args(c, deck, newLimit.toString())
        fun g(n: Int, key: String) = RItem("@t_srs_$key|${next(c.sched, n, today).interval}", act = Act("act_srs_grade", a + ("grade" to n.toString())))
        return Report("@c_srs_review", listOf(
            RB.H(c.deck + " · " + Md.baseName(c.path)), RB.Mono(c.front), RB.Mono("–––"), RB.Mono(c.back),
            RB.L(listOf(g(0, "again"), g(1, "hard"), g(2, "good"), g(3, "easy"))),
        ))
    }

    fun stats(v: Vault, today: String): Report {
        val all = cards(v)
        if (all.isEmpty()) return Report("@c_srs_stats", listOf(RB.H("@t_srs_none")))
        val rows = all.groupBy { it.deck }.toSortedMap().map { (d, cs) ->
            listOf(d, cs.size.toString(), cs.count { it.sched == null }.toString(), cs.count { due(it, today) }.toString(), cs.count { (it.sched?.interval ?: 0) >= 21 }.toString())
        }
        val fc = (1..7).map { k -> val d = Dates.shift(today, k); listOf(d, all.count { it.sched?.due == d }.toString()) }
        return Report("@c_srs_stats", listOf(
            RB.H("@t_srs_totals|" + counts(all, today)),
            RB.T(listOf("@t_col_deck", "@t_col_cards", "@t_col_new", "@t_col_due", "@t_col_mature"), rows),
            RB.H("@t_srs_forecast"),
            RB.T(listOf("@t_col_date", "@t_col_due"), fc),
        ))
    }

    fun noteReport(v: Vault, path: String, today: String): Report {
        val d = deckOf(v, path) ?: return Report("@c_srs_cards", listOf(RB.H("@t_srs_no_deck")))
        val cs = parse(path, v.text(path) ?: "", d)
        if (cs.isEmpty()) return Report("@c_srs_cards", listOf(RB.H("@t_srs_none")))
        return Report("@c_srs_cards", listOf(RB.T(listOf("@t_col_front", "@t_col_back", "@t_col_due"),
            cs.map { listOf(it.front.replace("\n", " "), it.back.replace("\n", " "), it.sched?.due ?: "—") })))
    }
}
