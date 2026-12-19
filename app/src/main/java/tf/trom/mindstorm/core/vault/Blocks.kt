package tf.trom.mindstorm.core.vault

/** Identificatori de bloc (`^id` la sfârșitul unei linii) și referințe la blocuri `((id))`. */
object Blocks {
    private val idRe = Regex("""\s\^([A-Za-z0-9\-]+)\s*$""")
    private val refRe = Regex("""\(\(([A-Za-z0-9\-]{2,})\)\)""")
    private val item = Regex("""^\s*([-*+]|\d+[.)])\s""")

    fun idOf(line: String): String? = idRe.find(line)?.groupValues?.get(1)

    /** Un id de 6 caractere (base 36) derivat din [seed], care nu se află în [taken]. */
    fun newId(seed: String, taken: Set<String>): String {
        var h = 0x811C9DC5.toInt()
        for (ch in seed) { h = (h xor ch.code) * 16777619 }
        var n = 0
        while (true) {
            val x = ((h xor (n * 0x9E3779B1.toInt())).toLong() and 0xFFFFFFFFL) % 2176782336L
            val id = x.toString(36).padStart(6, '0')
            if (id !in taken) return id
            n++
        }
    }

    /** Toate id-urile de bloc din vault. */
    fun all(v: Vault): Set<String> = v.paths.flatMapTo(HashSet()) { v.info(it)?.blocks?.keys.orEmpty() }

    /** Linia la care se pune id-ul pentru poziția [pos]: linia de listă, altfel ultima linie a paragrafului. Null dacă pozițiile nu duc la un bloc. */
    fun targetLine(text: String, pos: Int): Int? {
        val lines = text.split("\n")
        var off = 0
        var ln = lines.size - 1
        for (i in lines.indices) {
            if (pos <= off + lines[i].length) { ln = i; break }
            off += lines[i].length + 1
        }
        val fm = Md.frontmatter(text).second
        if (ln < fm || lines[ln].isBlank()) return null
        if (item.containsMatchIn(lines[ln]) || lines[ln].startsWith("#")) return ln
        var e = ln
        while (e + 1 < lines.size && lines[e + 1].isNotBlank() && !item.containsMatchIn(lines[e + 1]) && !lines[e + 1].startsWith("#") && !lines[e + 1].trimStart().startsWith("```")) e++
        return e
    }

    /** (cale, text) al blocului cu id-ul dat, din prima notă care îl are. */
    fun find(v: Vault, id: String): Pair<String, String>? {
        for (p in v.paths) if (v.info(p)?.blocks?.containsKey(id) == true) return p to (v.block(p, id) ?: "")
        return null
    }

    /** Blocurile cu id care conțin toate cuvintele date: (cale, id, text). */
    fun search(v: Vault, words: String, limit: Int = 20): List<Triple<String, String, String>> {
        val ws = words.lowercase().split(Regex("""\s+""")).filter { it.isNotEmpty() }
        val out = ArrayList<Triple<String, String, String>>()
        for (p in v.paths) {
            val b = v.info(p)?.blocks ?: continue
            for (id in b.keys.sorted()) {
                val t = v.block(p, id) ?: continue
                val low = t.lowercase()
                if (ws.all { low.contains(it) }) out.add(Triple(p, id, t))
                if (out.size >= limit) return out
            }
        }
        return out
    }

    /** Referințele `((id))` dintr-un text (în afara codului). */
    fun refs(text: String): List<String> = refRe.findAll(Md.mask(text)).map { it.groupValues[1] }.toList()

    /** Înlocuiește `((id))` cu textul blocului (pe o linie), pentru exporturi; referințele nerezolvate rămân. */
    fun expand(v: Vault, text: String): String {
        if (!text.contains("((")) return text
        val masked = Md.mask(text)
        val sb = StringBuilder()
        var last = 0
        for (m in refRe.findAll(masked)) {
            val t = find(v, m.groupValues[1])?.second ?: continue
            sb.append(text, last, m.range.first).append(oneLine(t))
            last = m.range.last + 1
        }
        return sb.append(text, last, text.length).toString()
    }

    private fun oneLine(t: String): String = t.split("\n").joinToString(" ") { it.trim().replace(item, "") }.trim()

    /** Raportul de verificare: referințe fără țintă și id-uri folosite de două ori în aceeași notă. */
    fun check(v: Vault): Report {
        val broken = ArrayList<RItem>()
        val dup = ArrayList<RItem>()
        val ids = all(v)
        for (p in v.paths) {
            val txt = v.text(p) ?: continue
            for (r in refs(txt).distinct()) if (r !in ids) broken.add(RItem("((" + r + "))", p, Md.baseName(p)))
            val seen = HashSet<String>()
            for (line in txt.split("\n")) idOf(line)?.let { if (!seen.add(it)) dup.add(RItem("^$it", p, Md.baseName(p))) }
        }
        val blocks = ArrayList<RB>()
        blocks.add(RB.H("@t_block_ids|${ids.size}"))
        blocks.add(RB.H("@t_block_broken|${broken.size}"))
        if (broken.isNotEmpty()) blocks.add(RB.L(broken))
        blocks.add(RB.H("@t_block_dup|${dup.size}"))
        if (dup.isNotEmpty()) blocks.add(RB.L(dup))
        return Report("@c_block_check", blocks)
    }
}
