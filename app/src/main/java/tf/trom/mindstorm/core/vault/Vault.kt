package tf.trom.mindstorm.core.vault

data class Backlink(val from: String, val link: Link)
data class Edge(val from: String, val to: String)
data class Graph(val nodes: List<String>, val edges: List<Edge>)
data class Hit(val path: String, val line: Int, val snippet: String, val score: Int)

/**
 * Indexul în memorie al unui vault: dosar de fișiere `.md`. Căile sunt relative, cu `/`, și se
 * termină în `.md`. Partea de disc este în [VaultStore]; aici totul este logică pură, testabilă.
 */
class Vault {
    private val src = LinkedHashMap<String, String>()
    private val parsed = HashMap<String, Parsed>()

    val paths: List<String> get() = src.keys.sorted()
    val size: Int get() = src.size

    /** Fișiere ascunse (cale care începe cu „.”, de ex. `.history/…`): nu sunt note, nu intră în index, dar se păstrează și pe disc. */
    private val hid = LinkedHashMap<String, String>()

    fun put(path: String, text: String) {
        if (path.startsWith(".")) { hid[path] = text; return }
        src[path] = text; parsed[path] = Md.parse(text)
    }
    fun remove(path: String) { if (path.startsWith(".")) hid.remove(path) else { src.remove(path); parsed.remove(path) } }
    fun text(path: String): String? = if (path.startsWith(".")) hid[path] else src[path]

    /** Căile fișierelor ascunse care încep cu [prefix], în ordine alfabetică. */
    fun hidden(prefix: String = "."): List<String> = hid.keys.filter { it.startsWith(prefix) }.sorted()
    fun info(path: String): Parsed? = parsed[path]
    fun title(path: String): String = Md.baseName(path)

    // ---- rezolvarea legăturilor ----

    /** Calea notei la care duce [target], sau null dacă nu există. Nume complet, apoi nume scurt, apoi alias. */
    fun resolve(target: String, from: String? = null): String? {
        val t = target.trim().removeSuffix(".md")
        if (t.isEmpty()) return from
        val tl = t.lowercase()
        src.keys.firstOrNull { it.removeSuffix(".md").lowercase() == tl }?.let { return it }
        val tail = "/$tl"
        val byName = src.keys.filter { val p = it.removeSuffix(".md").lowercase(); p.endsWith(tail) || p == tl }.sorted()
        if (byName.isNotEmpty()) {
            if (from != null) {
                val dir = from.substringBeforeLast('/', "")
                byName.firstOrNull { it.substringBeforeLast('/', "") == dir }?.let { return it }
            }
            return byName.minByOrNull { it.length }
        }
        return src.keys.sorted().firstOrNull { p ->
            aliases(p).any { it.lowercase() == tl }
        }
    }

    fun aliases(path: String): List<String> {
        val v = parsed[path]?.props?.get("aliases") ?: parsed[path]?.props?.get("alias") ?: return emptyList()
        return if (v is List<*>) v.map { it.toString() } else v.toString().split(",").map { it.trim() }.filter { it.isNotEmpty() }
    }

    fun outgoing(path: String): List<Link> = parsed[path]?.links.orEmpty()

    fun backlinks(path: String): List<Backlink> {
        val out = ArrayList<Backlink>()
        for ((p, info) in parsed) {
            if (p == path) continue
            for (l in info.links) if (resolve(l.target, p) == path) out.add(Backlink(p, l))
        }
        return out.sortedWith(compareBy({ it.from }, { it.link.line }))
    }

    /** Note care pomenesc titlul (sau un alias) fără să fie legate la ea. */
    fun unlinkedMentions(path: String): List<String> {
        val names = (listOf(title(path)) + aliases(path)).filter { it.length >= 3 }
        if (names.isEmpty()) return emptyList()
        val linked = backlinks(path).map { it.from }.toSet()
        return src.filterKeys { it != path && it !in linked }.filter { (_, txt) ->
            val m = Md.mask(Md.body(txt)).replace(Regex("""\[\[[^\]]*]]"""), " ").lowercase()
            names.any { m.contains(it.lowercase()) }
        }.keys.sorted()
    }

    /** Legături către note care nu există: țintă -> notele care o conțin. */
    fun unresolved(): Map<String, List<String>> {
        val out = sortedMapOf<String, MutableList<String>>()
        for ((p, info) in parsed) for (l in info.links) {
            if (l.target.isNotBlank() && resolve(l.target, p) == null && !l.target.contains("://")) out.getOrPut(l.target) { mutableListOf() }.let { if (p !in it) it.add(p) }
        }
        return out
    }

    fun orphans(): List<String> {
        val linkedTo = HashSet<String>()
        for ((p, info) in parsed) for (l in info.links) resolve(l.target, p)?.let { if (it != p) linkedTo.add(it) }
        return paths.filter { it !in linkedTo && outgoing(it).none { l -> resolve(l.target, it) != null && resolve(l.target, it) != it } }
    }

    // ---- graf ----

    fun graph(): Graph {
        val edges = LinkedHashSet<Edge>()
        for ((p, info) in parsed) for (l in info.links) {
            val t = resolve(l.target, p) ?: continue
            if (t != p) edges.add(Edge(p, t))
        }
        return Graph(paths, edges.toList())
    }

    /** Vecinătatea unei note până la [depth] pași, în ambele sensuri. */
    fun localGraph(path: String, depth: Int = 1): Graph {
        val g = graph()
        val seen = linkedSetOf(path)
        var frontier = setOf(path)
        repeat(depth) {
            val next = HashSet<String>()
            for (e in g.edges) {
                if (e.from in frontier && seen.add(e.to)) next.add(e.to)
                if (e.to in frontier && seen.add(e.from)) next.add(e.from)
            }
            frontier = next
        }
        return Graph(seen.toList(), g.edges.filter { it.from in seen && it.to in seen })
    }

    // ---- etichete ----

    /** Etichetă -> număr de note; o etichetă `a/b` o numără și pe `a`. */
    fun tagCounts(): Map<String, Int> {
        val out = sortedMapOf<String, Int>()
        for (info in parsed.values) {
            val all = HashSet<String>()
            for (t in info.tags) { var cur = ""; for (part in t.split('/')) { cur = if (cur.isEmpty()) part else "$cur/$part"; all.add(cur) } }
            for (t in all) out[t] = (out[t] ?: 0) + 1
        }
        return out
    }

    fun withTag(tag: String): List<String> {
        val t = tag.removePrefix("#").trimEnd('/')
        return paths.filter { p -> parsed[p]!!.tags.any { it == t || it.startsWith("$t/") } }
    }

    // ---- sarcini ----

    fun tasks(open: Boolean? = null): List<Pair<String, VTask>> =
        paths.flatMap { p -> parsed[p]!!.tasks.map { p to it } }.filter { open == null || it.second.done != open }

    // ---- căutare ----

    fun search(query: String, limit: Int = 100): List<Hit> {
        val expr = SearchParser(query).parse() ?: return emptyList()
        val hits = ArrayList<Hit>()
        for (p in paths) {
            val txt = src[p]!!
            if (!expr.matches(this, p, txt)) continue
            val low = expr.firstWord()?.lowercase()
            val lines = txt.split("\n")
            val ln = if (low != null) lines.indexOfFirst { it.lowercase().contains(low) }.coerceAtLeast(0) else 0
            val nameHit = low != null && Md.baseName(p).lowercase().contains(low)
            hits.add(Hit(p, ln, lines.getOrElse(ln) { "" }.trim().take(160), if (nameHit) 2 else 1))
        }
        return hits.sortedWith(compareBy({ -it.score }, { it.path })).take(limit)
    }

    // ---- redenumire / mutare ----

    /** Mută nota și rescrie legăturile din celelalte note. Întoarce numărul de note modificate. */
    fun rename(old: String, new: String): Int {
        val text = src[old] ?: return 0
        require(new.endsWith(".md")) { "calea trebuie să se termine în .md" }
        require(!src.containsKey(new)) { "există deja: $new" }
        val oldName = Md.baseName(old); val newName = Md.baseName(new)
        val oldFull = old.removeSuffix(".md")
        val unique = src.keys.count { Md.baseName(it) == oldName } == 1
        var changed = 0
        src.remove(old); parsed.remove(old)
        src[new] = text; parsed[new] = Md.parse(text)
        for (p in paths.toList()) {
            val before = src[p]!!
            val after = rewriteLinks(before, p, oldName, oldFull, newName, new.removeSuffix(".md"), unique)
            if (after != before) { put(p, after); changed++ }
        }
        return changed
    }

    private fun rewriteLinks(text: String, from: String, oldName: String, oldFull: String, newName: String, newFull: String, unique: Boolean, label: String? = null, newUnique: Boolean = true): String {
        val re = Regex("""(!?\[\[)([^\[\]|#^\n]*)([^\[\]\n]*]])""")
        return re.replace(text) { m ->
            val tgt = m.groupValues[2].trim().removeSuffix(".md")
            val hit = tgt.equals(oldFull, true) || (unique && tgt.equals(oldName, true) && !tgt.contains('/'))
            if (!hit) m.value
            else {
                val repl = if (tgt.contains('/') || !unique || !newUnique) newFull else newName
                var tail = m.groupValues[3]
                if (label != null && !m.groupValues[1].startsWith("!") && !tail.contains('|')) tail = tail.removeSuffix("]]") + "|" + label + "]]"
                m.groupValues[1] + repl + tail
            }
        }
    }

    /**
     * Textele celorlalte note așa cum ar arăta dacă legăturile spre [old] ar duce la [new]; vault-ul rămâne neschimbat.
     * Cu [keepLabel], `[[Vechi]]` devine `[[Nou|Vechi]]`, ca textul să se citească la fel.
     */
    fun retarget(old: String, new: String, keepLabel: Boolean = true): Map<String, String> {
        val oldName = Md.baseName(old); val newName = Md.baseName(new)
        val oldFull = old.removeSuffix(".md")
        val unique = src.keys.count { Md.baseName(it) == oldName } == 1
        val newUnique = src.keys.count { Md.baseName(it) == newName && it != old } <= 1
        val out = LinkedHashMap<String, String>()
        for (p in paths) {
            if (p == old) continue
            val before = src[p]!!
            val after = rewriteLinks(before, p, oldName, oldFull, newName, new.removeSuffix(".md"), unique, if (keepLabel && oldName != newName) oldName else null, newUnique)
            if (after != before) out[p] = after
        }
        return out
    }

    /** Numele sub care legăturile duc la notă: calea fără .md, numele scurt dacă e unic și aliasurile. */
    fun linkNames(path: String): Set<String> {
        val n = Md.baseName(path)
        val out = LinkedHashSet<String>()
        out.add(path.removeSuffix(".md"))
        if (src.keys.count { Md.baseName(it) == n } == 1) out.add(n)
        out.addAll(aliases(path))
        return out
    }

    // ---- note zilnice, șabloane, ID-uri ----

    /** Calea notei zilnice: folder + data formatată (aaaa-LL-zz implicit). */
    fun dailyPath(date: String, folder: String = "Daily"): String = (if (folder.isBlank()) "" else folder.trimEnd('/') + "/") + date + ".md"

    fun ensureDaily(date: String, folder: String = "Daily", template: String? = null): String {
        val p = dailyPath(date, folder)
        if (!src.containsKey(p)) put(p, applyTemplate(template ?: "# {{date}}\n\n## Tasks\n\n- [ ] \n\n## Notes\n\n", date, date))
        return p
    }

    fun applyTemplate(tpl: String, title: String, date: String, time: String = "00:00"): String =
        tpl.replace("{{title}}", title).replace("{{date}}", date).replace("{{time}}", time)
            .replace("{{yesterday}}", Dates.shift(date, -1)).replace("{{tomorrow}}", Dates.shift(date, 1))

    /** Nota „Zettelkasten": ID aaaaLLzzOOmm + titlu. */
    fun zettelPath(stamp: String, title: String, folder: String = ""): String =
        (if (folder.isBlank()) "" else folder.trimEnd('/') + "/") + stamp + " " + title.trim() + ".md"

    /** Creează notele lipsă pentru legăturile nerezolvate (ca „creează la click"). */
    fun createMissing(folder: String = ""): List<String> {
        val made = ArrayList<String>()
        for (t in unresolved().keys) {
            if (t.contains("..")) continue
            val p = (if (folder.isBlank()) "" else folder.trimEnd('/') + "/") + t.trim('/') + ".md"
            if (!src.containsKey(p)) { put(p, "# ${Md.baseName(p)}\n"); made.add(p) }
        }
        return made
    }

    // ---- fragmente (titluri, blocuri) și încorporări ----

    fun section(path: String, heading: String): String? {
        val txt = src[path] ?: return null
        val h = parsed[path]!!.headings
        val i = h.indexOfFirst { it.text.equals(heading, true) }
        if (i < 0) return null
        val lines = txt.split("\n")
        val end = h.drop(i + 1).firstOrNull { it.level <= h[i].level }?.line ?: lines.size
        return lines.subList(h[i].line, end).joinToString("\n").trimEnd()
    }

    fun block(path: String, id: String): String? {
        val txt = src[path] ?: return null
        val ln = parsed[path]!!.blocks[id] ?: return null
        val lines = txt.split("\n")
        val idRe = Regex("""\s\^$id\s*$""")
        // element de listă: doar elementul și subelementele lui
        Regex("""^(\s*)([-*+]|\d+[.)])\s""").find(lines[ln])?.let { m ->
            val ind = m.groupValues[1].replace("\t", "    ").length
            var e = ln
            while (e + 1 < lines.size && lines[e + 1].isNotBlank() && lines[e + 1].takeWhile { it == ' ' || it == '\t' }.replace("\t", "    ").length > ind) e++
            return (listOf(lines[ln].replace(idRe, "")) + lines.subList(ln + 1, e + 1)).joinToString("\n").trim()
        }
        var s = ln
        while (s > 0 && lines[s - 1].isNotBlank()) s--
        return lines.subList(s, ln + 1).joinToString("\n").replace(idRe, "").trim()
    }

    /** Textul unei încorporări ![[Notă#Titlu]] sau ![[Notă#^id]], cu o limită de adâncime contra ciclurilor. */
    fun embed(link: Link, from: String, depth: Int = 0): String {
        val p = resolve(link.target, from) ?: return ""
        if (depth > 3) return ""
        val raw = when {
            link.heading != null -> section(p, link.heading)
            link.block != null -> block(p, link.block)
            else -> Md.body(src[p] ?: "").trim()
        } ?: return ""
        return raw
    }

    // ---- statistici ----

    fun words(path: String): Int = Md.body(src[path] ?: "").split(Regex("""\s+""")).count { it.isNotBlank() }
}

object Dates {
    private fun leap(y: Int) = (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
    private fun dim(y: Int, m: Int) = intArrayOf(31, if (leap(y)) 29 else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31)[m - 1]

    /** Mută o dată aaaa-LL-zz cu [days] zile (pozitiv sau negativ). */
    fun shift(date: String, days: Int): String {
        val p = date.split("-")
        if (p.size != 3) return date
        var y = p[0].toIntOrNull() ?: return date
        var m = p[1].toIntOrNull() ?: return date
        var d = p[2].toIntOrNull() ?: return date
        var n = days
        while (n > 0) { d++; if (d > dim(y, m)) { d = 1; m++; if (m > 12) { m = 1; y++ } }; n-- }
        while (n < 0) { d--; if (d < 1) { m--; if (m < 1) { m = 12; y-- }; d = dim(y, m) }; n++ }
        return "%04d-%02d-%02d".format(y, m, d)
    }
}

// ---------------------------------------------------------------------------------------------

private sealed interface Q {
    fun matches(v: Vault, path: String, text: String): Boolean
    fun firstWord(): String? = null
}

private class QAnd(val a: List<Q>) : Q {
    override fun matches(v: Vault, path: String, text: String) = a.all { it.matches(v, path, text) }
    override fun firstWord() = a.firstNotNullOfOrNull { it.firstWord() }
}

private class QOr(val a: List<Q>) : Q {
    override fun matches(v: Vault, path: String, text: String) = a.any { it.matches(v, path, text) }
    override fun firstWord() = a.firstNotNullOfOrNull { it.firstWord() }
}

private class QNot(val q: Q) : Q {
    override fun matches(v: Vault, path: String, text: String) = !q.matches(v, path, text)
}

private class QWord(val w: String) : Q {
    override fun matches(v: Vault, path: String, text: String) =
        text.contains(w, true) || Md.baseName(path).contains(w, true)
    override fun firstWord() = w
}

private class QRegex(val re: Regex) : Q {
    override fun matches(v: Vault, path: String, text: String) = re.containsMatchIn(text)
}

private class QField(val key: String, val value: String) : Q {
    override fun matches(v: Vault, path: String, text: String): Boolean {
        val info = v.info(path) ?: return false
        return when (key) {
            "tag" -> v.withTag(value).contains(path)
            "path" -> path.contains(value, true)
            "file" -> Md.baseName(path).contains(value, true)
            "content" -> Md.body(text).contains(value, true)
            "line" -> text.split("\n").any { l -> value.split(' ').filter { it.isNotBlank() }.all { l.contains(it, true) } }
            "section" -> info.headings.any { it.text.contains(value, true) }
            "task" -> info.tasks.any { it.text.contains(value, true) }
            "task-todo" -> info.tasks.any { !it.done && it.text.contains(value, true) }
            "task-done" -> info.tasks.any { it.done && it.text.contains(value, true) }
            "prop" -> {
                val k = value.substringBefore('=').substringBefore(':').trim()
                val want = value.substringAfter('=', value.substringAfter(':', "")).trim()
                val got = info.props[k]
                got != null && (want.isEmpty() || (if (got is List<*>) got.any { it.toString().equals(want, true) } else got.toString().equals(want, true)))
            }
            else -> text.contains("$key:$value", true)
        }
    }
}

/** Gramatica căutării: cuvinte, "fraze", -negare, OR, (paranteze), /regex/ și operatori `tag:`, `path:`, `file:`... */
private class SearchParser(s: String) {
    private val toks = tokenize(s)
    private var i = 0

    fun parse(): Q? = if (toks.isEmpty()) null else orExpr()

    private fun orExpr(): Q {
        val parts = mutableListOf(andExpr())
        while (i < toks.size && toks[i] == "OR") { i++; parts.add(andExpr()) }
        return if (parts.size == 1) parts[0] else QOr(parts)
    }

    private fun andExpr(): Q {
        val parts = ArrayList<Q>()
        while (i < toks.size && toks[i] != "OR" && toks[i] != ")") parts.add(atom())
        return if (parts.size == 1) parts[0] else QAnd(parts)
    }

    private fun atom(): Q {
        var t = toks[i++]
        if (t == "(") { val q = orExpr(); if (i < toks.size && toks[i] == ")") i++; return q }
        if (t.startsWith("-") && t.length > 1) { toks[--i] = t.substring(1); return QNot(atom()) }
        if (t.length > 2 && t.startsWith("/") && t.endsWith("/")) {
            return try { QRegex(Regex(t.substring(1, t.length - 1), RegexOption.IGNORE_CASE)) } catch (e: Exception) { QWord(t) }
        }
        val c = t.indexOf(':')
        if (c > 0 && t.substring(0, c) in setOf("tag", "path", "file", "content", "line", "section", "task", "task-todo", "task-done", "prop")) {
            var v = t.substring(c + 1)
            if (v.startsWith("\"") && v.endsWith("\"") && v.length >= 2) v = v.substring(1, v.length - 1)
            if (v.startsWith("(") && v.endsWith(")")) v = v.substring(1, v.length - 1)
            return QField(t.substring(0, c), v)
        }
        if (t.startsWith("\"") && t.endsWith("\"") && t.length >= 2) t = t.substring(1, t.length - 1)
        return QWord(t)
    }

    private fun tokenize(s: String): MutableList<String> {
        val out = mutableListOf<String>()
        val sb = StringBuilder()
        var quote = false
        var paren = 0
        fun flush() { if (sb.isNotEmpty()) { out.add(sb.toString()); sb.clear() } }
        for (ch in s) {
            when {
                ch == '"' -> { quote = !quote; sb.append(ch) }
                quote -> sb.append(ch)
                ch == '(' && sb.isEmpty() -> { out.add("("); }
                ch == '(' -> { paren++; sb.append(ch) }
                ch == ')' && paren > 0 -> { paren--; sb.append(ch) }
                ch == ')' -> { flush(); out.add(")") }
                ch.isWhitespace() && paren == 0 -> flush()
                else -> sb.append(ch)
            }
        }
        flush()
        return out
    }
}
