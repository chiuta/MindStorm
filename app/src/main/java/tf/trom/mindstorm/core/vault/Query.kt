package tf.trom.mindstorm.core.vault

data class QueryResult(val kind: String, val columns: List<String>, val rows: List<List<String>>, val paths: List<String>)

/**
 * Interogări peste vault, cu limbajul propriu MINDSTORM (nu copiază sintaxa niciunui plugin):
 *
 *     list from #proiect where status = "activ" sort due asc limit 10
 *     table titlu, status from "Proiecte" where due < "2026-12-31"
 *     tasks from #proiect where not done
 *
 * `from`: `#etichetă`, `"dosar"` sau `[[Notă]]` (notele care leagă la ea). Câmpuri: orice proprietate,
 * plus `file.name`, `file.path`, `file.folder`, `file.tags`, `file.links`, `file.words`.
 */
object Query {
    private val cond = Regex("""^(.+?)\s*(<=|>=|!=|=|<|>|\bcontains\b)\s*(.+)$""", RegexOption.IGNORE_CASE)

    fun run(vault: Vault, q: String): QueryResult {
        val words = q.trim().replace(Regex("""\s+"""), " ")
        val kind = words.substringBefore(' ').lowercase()
        require(kind in setOf("list", "table", "tasks")) { "începe cu list, table sau tasks" }
        var rest = words.substringAfter(' ', "")
        fun cut(kw: String): String? {
            val m = Regex("""(?:^|\s)$kw\s""", RegexOption.IGNORE_CASE).find("$rest ") ?: return null
            val value = "$rest ".substring(m.range.last + 1)
            val next = Regex("""\s(from|where|sort|limit)\s""", RegexOption.IGNORE_CASE).find(" $value")
            val v = if (next != null) value.substring(0, next.range.first.coerceAtLeast(0)) else value
            return v.trim()
        }
        val cols = if (kind == "table") Regex("""\s(from|where|sort|limit)\s""", RegexOption.IGNORE_CASE).split(" $rest ", 2)[0].split(",").map { it.trim() }.filter { it.isNotEmpty() } else emptyList()
        val from = cut("from")
        val where = cut("where")
        val sort = cut("sort")
        val limit = cut("limit")?.toIntOrNull()
        rest = ""

        var paths = vault.paths
        if (from != null) paths = fromFilter(vault, from)
        if (where != null) paths = paths.filter { evalWhere(vault, it, where) }
        if (sort != null) {
            val f = sort.substringBefore(' ').trim()
            val desc = sort.lowercase().endsWith(" desc")
            val cmp = Comparator<String> { a, b -> cmpVal(field(vault, a, f), field(vault, b, f)) }
            paths = paths.sortedWith(if (desc) cmp.reversed() else cmp)
        }
        if (limit != null) paths = paths.take(limit)

        if (kind == "tasks") {
            val rows = ArrayList<List<String>>()
            val pp = ArrayList<String>()
            for (p in paths) for (t in vault.info(p)!!.tasks) {
                if (where != null && where.lowercase().trim() == "not done" && t.done) continue
                rows.add(listOf((if (t.done) "[x] " else "[ ] ") + t.text, vault.title(p))); pp.add(p)
            }
            return QueryResult("tasks", listOf("task", "file"), rows, pp)
        }
        if (kind == "list") return QueryResult("list", listOf("file"), paths.map { listOf(vault.title(it)) }, paths)
        val use = cols.ifEmpty { listOf("file.name") }
        return QueryResult("table", use, paths.map { p -> use.map { fieldStr(vault, p, it) } }, paths)
    }

    /**
     * Notele alese de o expresie: gol = toate; `#etichetă`, `dosar` sau `"dosar"`, `[[Notă]]`;
     * urmată, dacă vrei, de `where <condiție>` (aceleași condiții ca în interogări).
     */
    fun scope(v: Vault, expr: String): List<String> {
        val m = Regex("""^(.*?)(?:\s+where\s+(.+))?$""", RegexOption.IGNORE_CASE).matchEntire(" " + expr.trim()) ?: return v.paths
        val from = m.groupValues[1].trim()
        val where = m.groupValues[2].trim()
        var paths = if (from.isEmpty()) v.paths else fromFilter(v, if (from.startsWith("#") || from.startsWith("[[") || from.startsWith("\"")) from else "\"" + from.trim('/') + "\"")
        if (where.isNotEmpty()) paths = paths.filter { evalWhere(v, it, where) }
        return paths
    }

    private fun fromFilter(v: Vault, from: String): List<String> {
        val f = from.trim()
        return when {
            f.startsWith("#") -> v.withTag(f)
            f.startsWith("[[") -> { val t = v.resolve(f.removePrefix("[[").removeSuffix("]]")); if (t == null) emptyList() else v.backlinks(t).map { it.from }.distinct() }
            f.startsWith("\"") -> { val d = f.trim('"').trim('/'); v.paths.filter { it.startsWith("$d/") } }
            else -> v.paths
        }
    }

    private fun evalWhere(v: Vault, p: String, w: String): Boolean {
        if (w.lowercase().trim() == "not done") return true
        return w.split(Regex("""\s+or\s+""", RegexOption.IGNORE_CASE)).any { orPart ->
            orPart.split(Regex("""\s+and\s+""", RegexOption.IGNORE_CASE)).all { evalCond(v, p, it.trim()) }
        }
    }

    private fun evalCond(v: Vault, p: String, c: String): Boolean {
        if (c.lowercase().startsWith("not ")) return !evalCond(v, p, c.substring(4))
        val m = cond.matchEntire(c) ?: return field(v, p, c) != null
        val left = field(v, p, m.groupValues[1].trim())
        val right = m.groupValues[3].trim().trim('"')
        val op = m.groupValues[2].lowercase()
        if (op == "contains") return when (left) { is List<*> -> left.any { it.toString().equals(right, true) }; null -> false; else -> left.toString().contains(right, true) }
        if (left == null) return op == "!=" && right.isNotEmpty()
        val d = cmpVal(left, right)
        return when (op) { "=" -> d == 0; "!=" -> d != 0; "<" -> d < 0; ">" -> d > 0; "<=" -> d <= 0; else -> d >= 0 }
    }

    private fun cmpVal(a: Any?, b: Any?): Int {
        if (a == null && b == null) return 0
        if (a == null) return 1
        if (b == null) return -1
        val x = a.toString().toDoubleOrNull(); val y = b.toString().toDoubleOrNull()
        return if (x != null && y != null) x.compareTo(y) else a.toString().lowercase().compareTo(b.toString().lowercase())
    }

    fun field(v: Vault, p: String, f: String): Any? = when (f) {
        "file.name" -> Md.baseName(p)
        "file.path" -> p
        "file.folder" -> p.substringBeforeLast('/', "")
        "file.tags" -> v.info(p)?.tags?.toList()
        "file.links" -> v.outgoing(p).map { it.target }
        "file.words" -> v.words(p).toDouble()
        "done" -> null
        else -> Fields.get(v, p, f)
    }

    private fun fieldStr(v: Vault, p: String, f: String): String = when (val x = field(v, p, f)) {
        null -> ""
        is List<*> -> x.joinToString(", ")
        is Double -> if (x == Math.floor(x) && !x.isInfinite()) x.toLong().toString() else x.toString()
        else -> x.toString()
    }
}
