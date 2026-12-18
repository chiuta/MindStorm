package tf.trom.mindstorm.core.vault

/** O legătură dintr-o notă: [[Notă#Titlu^bloc|alias]], ![[Notă]] sau [text](cale.md). */
data class Link(
    val target: String,
    val heading: String? = null,
    val block: String? = null,
    val alias: String? = null,
    val embed: Boolean = false,
    /** Linia (de la 0) din textul întreg al fișierului. */
    val line: Int = 0,
)

data class VTask(val line: Int, val text: String, val status: Char, val due: String? = null) {
    val done get() = status == 'x' || status == 'X'
}

data class Heading(val level: Int, val text: String, val line: Int)

data class Parsed(
    val props: Map<String, Any>,
    /** Prima linie după frontmatter. */
    val bodyLine: Int,
    val links: List<Link>,
    val tags: Set<String>,
    val tasks: List<VTask>,
    val headings: List<Heading>,
    /** id de bloc -> linia lui. */
    val blocks: Map<String, Int>,
)

/**
 * Analiza textului Markdown al unei note: proprietăți (frontmatter), legături, etichete, sarcini,
 * titluri și identificatori de bloc. Scris pornind de la descrierea publică a sintaxei, nu de la
 * codul vreunei aplicații.
 */
object Md {
    private val wiki = Regex("""(!?)\[\[([^\[\]\n]+)]]""")
    private val mdLink = Regex("""(!?)\[([^\]\n]*)]\(([^)\s]+)\)""")
    private val tag = Regex("""(?<![\p{L}\p{N}_/&#\\])#([\p{L}\p{N}_\-/]*\p{L}[\p{L}\p{N}_\-/]*)""")
    private val task = Regex("""^\s*[-*+]\s+\[(.)]\s+(.*)$""")
    private val head = Regex("""^(#{1,6})\s+(.*?)(?:\s+#+)?\s*$""")
    private val blockId = Regex("""\s\^([A-Za-z0-9\-]+)\s*$""")
    private val due = Regex("""(?:📅|due::?)\s*(\d{4}-\d{2}-\d{2})""")

    /** Împarte textul în (proprietăți, prima linie a corpului). */
    fun frontmatter(text: String): Pair<Map<String, Any>, Int> {
        val lines = text.split("\n")
        if (lines.isEmpty() || lines[0].trim() != "---") return emptyMap<String, Any>() to 0
        var end = -1
        for (i in 1 until lines.size) if (lines[i].trim() == "---" || lines[i].trim() == "...") { end = i; break }
        if (end < 0) return emptyMap<String, Any>() to 0
        return parseProps(lines.subList(1, end)) to end + 1
    }

    private fun scalar(s: String): Any {
        val v = s.trim()
        if (v.length >= 2 && ((v.first() == '"' && v.last() == '"') || (v.first() == '\'' && v.last() == '\''))) return v.substring(1, v.length - 1)
        if (v == "true") return true
        if (v == "false") return false
        v.toDoubleOrNull()?.let { if (v.matches(Regex("-?\\d+(\\.\\d+)?"))) return it }
        return v
    }

    private val wikiTok = Regex("""\[\[[^\[\]\n]+]]""")

    /** Valoare formată doar din `[[legături]]` (scrise fără ghilimele, cu sau fără virgule): lista lor; altfel null. */
    private fun wikiOnly(rest: String): List<String>? {
        val toks = wikiTok.findAll(rest).map { it.value }.toList()
        if (toks.isEmpty()) return null
        return if (wikiTok.replace(rest, "").replace(",", "").isBlank()) toks else null
    }

    fun parseProps(lines: List<String>): Map<String, Any> {
        val out = LinkedHashMap<String, Any>()
        var key: String? = null
        for (raw in lines) {
            if (raw.isBlank() || raw.trimStart().startsWith("#")) continue
            val item = Regex("""^\s+-\s+(.*)$""").matchEntire(raw) ?: Regex("""^-\s+(.*)$""").matchEntire(raw)
            if (item != null && key != null) {
                @Suppress("UNCHECKED_CAST")
                val cur = (out[key] as? MutableList<Any>) ?: mutableListOf<Any>().also { out[key!!] = it }
                cur.add(scalar(item.groupValues[1]))
                continue
            }
            val i = raw.indexOf(':')
            if (i <= 0) continue
            key = raw.substring(0, i).trim()
            val rest = raw.substring(i + 1).trim()
            when {
                rest.isEmpty() -> out[key] = mutableListOf<Any>()
                wikiOnly(rest) != null -> wikiOnly(rest)!!.let { t -> out[key] = if (t.size == 1) t[0] else t.toMutableList<Any>() }
                rest.startsWith("[") && rest.endsWith("]") ->
                    out[key] = rest.substring(1, rest.length - 1).split(",").map { it.trim() }.filter { it.isNotEmpty() }.map { scalar(it) }.toMutableList()
                else -> out[key] = scalar(rest)
            }
        }
        // chei fără valori și fără elemente: șir gol
        for (k in out.keys.toList()) { val v = out[k]; if (v is List<*> && v.isEmpty()) out[k] = "" }
        return out
    }

    /** Înlocuiește cu spații codul (``` și `…`), comentariile %%…%% și HTML-ul de comentariu, păstrând liniile. */
    fun mask(text: String): String {
        val sb = StringBuilder(text.length)
        var fence = false
        var comment = false
        for ((n, line) in text.split("\n").withIndex()) {
            if (n > 0) sb.append('\n')
            if (line.trimStart().startsWith("```") || line.trimStart().startsWith("~~~")) {
                fence = !fence
                sb.append(" ".repeat(line.length)); continue
            }
            if (fence) { sb.append(" ".repeat(line.length)); continue }
            var i = 0
            while (i < line.length) {
                if (comment) {
                    if (line.startsWith("%%", i)) { comment = false; sb.append("  "); i += 2 } else { sb.append(' '); i++ }
                } else if (line.startsWith("%%", i)) { comment = true; sb.append("  "); i += 2 }
                else if (line[i] == '`') {
                    val j = line.indexOf('`', i + 1)
                    if (j < 0) { sb.append(line[i]); i++ } else { sb.append(" ".repeat(j - i + 1)); i = j + 1 }
                } else { sb.append(line[i]); i++ }
            }
        }
        return sb.toString()
    }

    fun parse(text: String): Parsed {
        val (props, start) = frontmatter(text)
        val masked = mask(text).split("\n")
        val raw = text.split("\n")
        val links = ArrayList<Link>()
        val tags = LinkedHashSet<String>()
        val tasks = ArrayList<VTask>()
        val heads = ArrayList<Heading>()
        val blocks = LinkedHashMap<String, Int>()
        for (n in start until masked.size) {
            val m = masked[n]
            for (w in wiki.findAll(m)) links.add(wikiLink(w.groupValues[2], w.groupValues[1] == "!", n))
            for (l in mdLink.findAll(m)) {
                val t = l.groupValues[3]
                if (t.contains("://") || t.startsWith("mailto:") || t.startsWith("#")) continue
                val dec = t.replace("%20", " ")
                val hash = dec.indexOf('#')
                val path = (if (hash >= 0) dec.substring(0, hash) else dec).removeSuffix(".md")
                links.add(Link(path, if (hash >= 0) dec.substring(hash + 1).ifBlank { null } else null, null, l.groupValues[2].ifBlank { null }, l.groupValues[1] == "!", n))
            }
            if (!head.matches(m)) for (t in tag.findAll(m)) addTag(tags, t.groupValues[1])
            task.matchEntire(m)?.let { t ->
                val txt = raw[n].substringAfter("]").trim()
                tasks.add(VTask(n, txt, t.groupValues[1][0], due.find(txt)?.groupValues?.get(1)))
            }
            head.matchEntire(m)?.let { h -> heads.add(Heading(h.groupValues[1].length, h.groupValues[2].trim(), n)) }
            blockId.find(m)?.let { blocks[it.groupValues[1]] = n }
        }
        (props["tags"] ?: props["tag"])?.let { v ->
            val list = if (v is List<*>) v.map { it.toString() } else v.toString().split(",", " ")
            list.map { it.trim().removePrefix("#") }.filter { it.isNotEmpty() }.forEach { addTag(tags, it) }
        }
        return Parsed(props, start, links, tags, tasks, heads, blocks)
    }

    private fun addTag(into: MutableSet<String>, t: String) { into.add(t.trimEnd('/')) }

    private fun wikiLink(inner: String, embed: Boolean, line: Int): Link {
        val bar = inner.indexOf('|')
        val alias = if (bar >= 0) inner.substring(bar + 1).trim().ifBlank { null } else null
        val core = if (bar >= 0) inner.substring(0, bar) else inner
        val hash = core.indexOf('#')
        var target = (if (hash >= 0) core.substring(0, hash) else core).trim()
        var heading: String? = null
        var block: String? = null
        if (hash >= 0) {
            val rest = core.substring(hash + 1).trim()
            if (rest.startsWith("^")) block = rest.substring(1) else heading = rest.ifBlank { null }
        } else if (target.contains("^")) {
            block = target.substringAfter("^"); target = target.substringBefore("^").trim()
        }
        return Link(target.removeSuffix(".md"), heading, block, alias, embed, line)
    }

    /** Textul corpului, fără frontmatter. */
    fun body(text: String): String {
        val (_, start) = frontmatter(text)
        return text.split("\n").drop(start).joinToString("\n")
    }

    /** Un titlu apare în text ca „# Titlu": prima linie H1 sau numele fișierului. */
    fun titleOf(path: String, text: String): String {
        val p = parse(text)
        return p.headings.firstOrNull { it.level == 1 }?.text ?: baseName(path)
    }

    fun baseName(path: String): String = path.substringAfterLast('/').removeSuffix(".md")
}
