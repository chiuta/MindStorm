package tf.trom.mindstorm.core.vault

/**
 * Câmpurile unei note, pentru vederi, formule și interogări: proprietățile din front matter,
 * câmpurile din text (`cheie:: valoare`, `[cheie:: valoare]`, `(cheie:: valoare)`) și câmpurile `file.*`.
 * Un câmp se caută întâi exact, apoi fără să țină seama de litere mari/mici.
 */
object Fields {
    private val whole = Regex("""^\s*(?:[-*+]\s+)?([\p{L}\p{N}_][\p{L}\p{N}_ \-]*?)::\s*(.*?)\s*$""")
    private val bracket = Regex("""[\[(]([\p{L}\p{N}_][\p{L}\p{N}_ \-]*?)::\s*([^\])]*?)\s*[\])]""")
    private val wiki = Regex("""\[\[([^\[\]|#^\n]+)(?:#[^\[\]|\n]*)?(?:\|[^\[\]\n]*)?]]""")
    private val dateRe = Regex("""^\d{4}-\d{2}-\d{2}""")

    /** Valoarea tipată a unui text: număr, adevărat/fals, listă (separată prin virgule), altfel text. */
    fun value(raw: String): Any? {
        val v = raw.trim()
        if (v.isEmpty()) return null
        val parts = splitTop(v)
        if (parts.size > 1) return parts.map { single(it) }
        return single(v)
    }

    private fun single(s: String): Any? {
        val v = s.trim()
        if (v.length >= 2 && ((v.first() == '"' && v.last() == '"') || (v.first() == '\'' && v.last() == '\''))) return v.substring(1, v.length - 1)
        if (v == "true") return true
        if (v == "false") return false
        if (Regex("-?\\d+(\\.\\d+)?").matches(v)) return v.toDouble()
        return v
    }

    /** Împarte la virgule care nu sunt în `[[ ]]` sau între ghilimele. */
    fun splitTop(s: String): List<String> {
        val out = ArrayList<String>()
        val cur = StringBuilder()
        var depth = 0
        var q = ' '
        var i = 0
        while (i < s.length) {
            val c = s[i]
            when {
                q != ' ' -> { cur.append(c); if (c == q) q = ' ' }
                c == '"' || c == '\'' -> { q = c; cur.append(c) }
                s.startsWith("[[", i) -> { depth++; cur.append("[["); i++ }
                s.startsWith("]]", i) && depth > 0 -> { depth--; cur.append("]]"); i++ }
                c == ',' && depth == 0 -> { out.add(cur.toString().trim()); cur.clear() }
                else -> cur.append(c)
            }
            i++
        }
        out.add(cur.toString().trim())
        return out.filter { it.isNotEmpty() }
    }

    /** Proprietățile și câmpurile din text ale unei note. */
    fun all(v: Vault, p: String): Map<String, Any?> {
        val m = LinkedHashMap<String, Any?>()
        v.info(p)?.props?.forEach { (k, x) -> m[k] = x }
        val t = v.text(p) ?: return m
        if (!t.contains("::")) return m
        val start = Md.frontmatter(t).second
        val seen = LinkedHashMap<String, MutableList<Any?>>()
        fun add(k: String, raw: String) {
            val key = k.trim()
            if (key.isEmpty()) return
            val x = value(raw)
            if (x == null) return
            val l = seen.getOrPut(key) { ArrayList() }
            if (x is List<*>) l.addAll(x) else l.add(x)
        }
        val lines = Md.mask(t).split("\n")
        for (i in start until lines.size) {
            val line = lines[i]
            if (!line.contains("::")) continue
            val w = whole.matchEntire(line)
            if (w != null) { add(w.groupValues[1], w.groupValues[2]); continue }
            for (b in bracket.findAll(line)) add(b.groupValues[1], b.groupValues[2])
        }
        for ((k, l) in seen) if (!m.containsKey(k)) m[k] = if (l.size == 1) l[0] else l
        return m
    }

    /** Valoarea câmpului `name` al notei `p`, folosind (opțional) un dicționar deja calculat pentru acea notă. */
    fun get(v: Vault, p: String, name: String, own: Map<String, Any?>? = null): Any? {
        val n = name.trim()
        if (n.startsWith("file.", true)) return file(v, p, n.substring(5).lowercase())
        val m = own ?: all(v, p)
        if (m.containsKey(n)) return m[n]
        for ((k, x) in m) if (k.equals(n, true)) return x
        return null
    }

    private fun file(v: Vault, p: String, key: String): Any? = when (key) {
        "name" -> Md.baseName(p)
        "path" -> p
        "folder" -> p.substringBeforeLast('/', "")
        "ext" -> "md"
        "tags" -> v.info(p)?.tags?.sorted()
        "links", "outlinks" -> v.outgoing(p).map { it.target }.distinct()
        "inlinks", "backlinks" -> v.backlinks(p).map { Md.baseName(it.from) }.distinct()
        "aliases" -> v.aliases(p)
        "words" -> v.words(p).toDouble()
        "size" -> (v.text(p)?.length ?: 0).toDouble()
        "tasks" -> (v.info(p)?.tasks?.size ?: 0).toDouble()
        "tasks_open" -> (v.info(p)?.tasks?.count { !it.done } ?: 0).toDouble()
        "headings" -> (v.info(p)?.headings?.size ?: 0).toDouble()
        "day" -> Md.baseName(p).let { if (dateRe.matches(it)) it else null }
        else -> null
    }

    /** Notele către care duce o valoare: fiecare `[[legătură]]` din text sau din elementele unei liste, rezolvată în vault. */
    fun links(v: Vault, x: Any?, from: String? = null): List<String> {
        val out = ArrayList<String>()
        fun scan(o: Any?) {
            when (o) {
                null -> {}
                is List<*> -> o.forEach { scan(it) }
                else -> for (m in wiki.findAll(o.toString())) v.resolve(m.groupValues[1].trim(), from)?.let { if (it !in out) out.add(it) }
            }
        }
        scan(x)
        return out
    }

    /** Textul unei valori pentru celule: număr întreg fără „.0”, liste cu virgule, `[[Notă|alias]]` ca „alias”. */
    fun show(x: Any?): String = when (x) {
        null -> ""
        is Double -> num(x)
        is Boolean -> if (x) "true" else "false"
        is List<*> -> x.joinToString(", ") { show(it) }
        else -> unwiki(x.toString())
    }

    fun num(d: Double): String = if (d == Math.floor(d) && !d.isInfinite() && Math.abs(d) < 1e15) d.toLong().toString() else {
        val r = Math.round(d * 1e6) / 1e6
        if (r == Math.floor(r)) r.toLong().toString() else r.toString()
    }

    private fun unwiki(s: String): String = if (!s.contains("[[")) s else wiki.replace(s) { m ->
        val full = m.value
        val alias = full.substringAfter('|', "").removeSuffix("]]")
        if (alias.isNotEmpty()) alias else m.groupValues[1].trim()
    }

    fun isDate(x: Any?): Boolean = x is String && dateRe.containsMatchIn(x)

    /** Primele 10 caractere dacă valoarea începe cu o dată `AAAA-LL-ZZ`. */
    fun date(x: Any?): String? = if (x is String && dateRe.containsMatchIn(x.trim())) x.trim().substring(0, 10).takeIf { DateX.parse(it) != null } else null

    fun number(x: Any?): Double? = when (x) {
        null -> null
        is Double -> x
        is Boolean -> if (x) 1.0 else 0.0
        is List<*> -> null
        else -> x.toString().trim().toDoubleOrNull()
    }
}
