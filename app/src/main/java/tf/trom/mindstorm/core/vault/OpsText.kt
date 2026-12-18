package tf.trom.mindstorm.core.vault

/** Nume de fișiere și căi pentru note noi. */
object Names {
    /** Titlu → nume de fișier, fără caracterele care sunt interzise sau strică legăturile. */
    fun file(title: String): String =
        title.replace(Regex("""[\\/:*?"<>|#^\[\]]"""), " ").replace(Regex("""\s+"""), " ").trim().trim('.').trim().ifEmpty { "Untitled" }.take(120).trim()

    fun path(folder: String, name: String): String = (if (folder.isBlank()) "" else folder.trim().trim('/') + "/") + name + ".md"

    /** O cale liberă: adaugă „ 2”, „ 3” … dacă există deja (fără deosebire de litere) sau e în [taken]. */
    fun free(v: Vault, folder: String, name: String, taken: Collection<String> = emptyList()): String {
        val used = (v.paths + taken).map { it.lowercase() }.toSet()
        var p = path(folder, name)
        var i = 2
        while (p.lowercase() in used) { p = path(folder, "$name $i"); i++ }
        return p
    }

    fun folder(path: String): String = path.substringBeforeLast('/', "")
}

/** Secțiuni: un titlu și tot ce urmează până la următorul titlu de același nivel sau mai sus. */
object Sections {
    /** (prima linie, linia de după ultima) pentru titlul cu indexul [i] din `Md.parse(text).headings`. */
    fun range(text: String, i: Int): Pair<Int, Int>? {
        val hs = Md.parse(text).headings
        if (i !in hs.indices) return null
        val all = text.split("\n")
        var end = if (all.size > 1 && all[all.size - 1].isEmpty()) all.size - 1 else all.size
        for (j in i + 1 until hs.size) if (hs[j].level <= hs[i].level) { end = hs[j].line; break }
        return hs[i].line to end
    }

    /** Indexul titlului care cuprinde linia [line] (cel mai apropiat de deasupra), sau null. */
    fun at(text: String, line: Int): Int? {
        var r: Int? = null
        for ((i, h) in Md.parse(text).headings.withIndex()) if (h.line <= line) r = i else break
        return r
    }

    fun lineOf(text: String, offset: Int): Int = text.substring(0, offset.coerceIn(0, text.length)).count { it == '\n' }

    /** Primul titlu devine de nivel 1, celelalte coboară la fel (minim 1); blocurile de cod rămân neatinse. */
    fun promote(lines: List<String>): List<String> {
        val re = Regex("""^(#{1,6})(\s+.*)$""")
        var fence = false
        var first = 0
        for (l in lines) {
            if (l.trimStart().startsWith("```") || l.trimStart().startsWith("~~~")) { fence = !fence; continue }
            if (!fence) { val m = re.matchEntire(l); if (m != null) { first = m.groupValues[1].length; break } }
        }
        if (first <= 1) return lines
        val d = first - 1
        fence = false
        return lines.map { l ->
            if (l.trimStart().startsWith("```") || l.trimStart().startsWith("~~~")) { fence = !fence; l }
            else {
                val m = if (fence) null else re.matchEntire(l)
                if (m == null) l else "#".repeat((m.groupValues[1].length - d).coerceAtLeast(1)) + m.groupValues[2]
            }
        }
    }

    /** Ce rămâne în locul textului mutat: legătură, încorporare sau nimic. */
    fun leave(mode: String, name: String): String = when (mode) { "embed" -> "![[$name]]"; "none" -> ""; else -> "[[$name]]" }
}

/** Operații cu etichete în text: redenumire, ștergere, adăugare, în corp și în proprietățile `tags`. */
object TagOps {
    fun norm(t: String): String = t.trim().removePrefix("#").trim().trimEnd('/')

    private val before = """(?<![\p{L}\p{N}_/&#\\])#"""
    private val headRe = Regex("""^#{1,6}\s""")

    private fun same(tag: String) = Regex(before + Regex.escape(tag) + """(?![\p{L}\p{N}_\-])""", RegexOption.IGNORE_CASE)
    private fun withKids(tag: String) = Regex(before + Regex.escape(tag) + """(?:/[\p{L}\p{N}_\-/]*)?(?![\p{L}\p{N}_\-])""", RegexOption.IGNORE_CASE)

    /** Înlocuiește fiecare potrivire din corp (nu din cod, comentarii sau titluri); `f` primește textul potrivit. */
    private fun inline(text: String, r: Regex, f: (String) -> String): String {
        val start = Md.frontmatter(text).second
        val lines = text.split("\n")
        val masked = Md.mask(text).split("\n")
        val out = ArrayList<String>(lines.size)
        for ((n, line) in lines.withIndex()) {
            if (n < start || headRe.containsMatchIn(masked[n])) { out.add(line); continue }
            val ms = r.findAll(masked[n]).toList()
            if (ms.isEmpty()) { out.add(line); continue }
            var s = line
            for (m in ms.asReversed()) s = s.substring(0, m.range.first) + f(s.substring(m.range.first, m.range.last + 1)) + s.substring(m.range.last + 1)
            out.add(s)
        }
        return out.joinToString("\n")
    }

    private fun removeInline(text: String, f: String): String {
        val marked = inline(text, withKids(f)) { "\u0000" }
        if (!marked.contains('\u0000')) return text
        return marked.split("\n").joinToString("\n") { line ->
            if (!line.contains('\u0000')) line else {
                val lead = line.takeWhile { it == ' ' || it == '\t' }
                val rest = line.substring(lead.length).replace(Regex("""[ \t]*\u0000"""), "").replace(Regex("""[ \t]{2,}"""), " ").trim()
                if (rest.isEmpty()) "" else lead + rest
            }
        }
    }

    private fun mapItems(items: List<String>, f: String, t: String): List<String> {
        val out = ArrayList<String>()
        for (raw in items) {
            val x = norm(raw)
            val low = x.lowercase(); val fl = f.lowercase()
            val n = when {
                low == fl -> t
                low.startsWith("$fl/") -> if (t.isEmpty()) "" else t + x.substring(f.length)
                else -> x
            }
            if (n.isNotEmpty() && out.none { it.equals(n, true) }) out.add(n)
        }
        return out
    }

    private fun front(text: String, f: String, t: String): String {
        val props = Md.frontmatter(text).first
        var s = text
        for (key in listOf("tags", "tag")) {
            if (!props.containsKey(key)) continue
            val items = Props.items(s, key)
            val mapped = mapItems(items, f, t)
            if (mapped == items.map { norm(it) }) continue
            s = if (mapped.isEmpty()) Props.remove(s, key) else Props.set(s, key, Props.list(mapped))
        }
        return s
    }

    /** Redenumește [from] în [to] (și copiii lui `from/…`); cu [to] gol, șterge eticheta împreună cu copiii. */
    fun rename(text: String, from: String, to: String): String {
        val f = norm(from); val t = norm(to)
        if (f.isEmpty()) return text
        val body = if (t.isEmpty()) removeInline(text, f) else inline(text, same(f)) { "#$t" }
        return front(body, f, t)
    }

    /** Adaugă eticheta în proprietatea `tags`, dacă nota nu o are deja. */
    fun add(text: String, tag: String): String {
        val t = norm(tag)
        if (t.isEmpty() || Md.parse(text).tags.any { it.equals(t, true) }) return text
        return Props.addItem(text, "tags", t)
    }

    /** Notele din [paths] al căror text se schimbă, cu textul nou. */
    fun renameAll(v: Vault, paths: List<String>, from: String, to: String): Map<String, String> {
        val out = LinkedHashMap<String, String>()
        for (p in paths) { val a = v.text(p) ?: continue; val b = rename(a, from, to); if (a != b) out[p] = b }
        return out
    }
}

/** Legături: înlocuirea lor cu text simplu și legarea automată a numelor de note care apar în text. */
object Links {
    private val wiki = Regex("""(!?)\[\[([^\[\]|#^\n]*)([^\[\]\n]*]])""")

    /** Înlocuiește legăturile către [targets] cu textul lor (aliasul sau ținta); încorporările spre ele dispar. */
    fun strip(text: String, targets: Set<String>, dropEmbeds: Boolean = true): String {
        val low = targets.map { it.lowercase() }.toSet()
        return wiki.replace(text) { m ->
            val tgt = m.groupValues[2].trim().removeSuffix(".md")
            if (tgt.lowercase() !in low) m.value
            else if (m.groupValues[1] == "!") (if (dropEmbeds) "" else m.value)
            else {
                val tail = m.groupValues[3].removeSuffix("]]")
                val alias = if (tail.contains('|')) tail.substringAfter('|').trim() else ""
                if (alias.isNotEmpty()) alias else tgt
            }
        }
    }

    /** Redenumește titlul [old] în [new] în legăturile `[[Notă#Titlu]]` care duc la [path]; [self] = nota însăși (pentru `[[#Titlu]]`). */
    fun renameHeading(v: Vault, text: String, from: String, path: String, old: String, new: String): String {
        val re = Regex("""(!?\[\[)([^\[\]|#^\n]*)#([^\[\]|^\n#]*)((?:\|[^\[\]\n]*)?]])""")
        return re.replace(text) { m ->
            val tgt = m.groupValues[2].trim()
            val to = if (tgt.isEmpty()) from else v.resolve(tgt, from)
            if (to == path && m.groupValues[3].trim().equals(old, true)) m.groupValues[1] + m.groupValues[2] + "#" + new + m.groupValues[4] else m.value
        }
    }
}

object AutoLink {
    private val skip = Regex("""!?\[\[[^\]\n]*]]|!?\[[^\]\n]*]\([^)\n]*\)|https?://\S+|<[^>\n]+>|\[[^\]\n]*]""")
    private val headRe = Regex("""^#{1,6}\s""")

    /** Ținta unei legături spre notă: numele scurt dacă e unic, altfel calea fără .md. */
    fun target(v: Vault, p: String): String {
        val n = Md.baseName(p)
        return if (v.paths.count { Md.baseName(it) == n } == 1) n else p.removeSuffix(".md")
    }

    /** Nume care pot fi legate (titlu și aliasuri, cel puțin 3 litere) -> ținta legăturii. */
    fun names(v: Vault, paths: List<String>): List<Pair<String, String>> {
        val counts = v.paths.groupingBy { Md.baseName(it) }.eachCount()
        val out = ArrayList<Pair<String, String>>()
        for (p in paths) {
            val n = Md.baseName(p)
            val t = if (counts[n] == 1) n else p.removeSuffix(".md")
            if (n.length >= 3) out.add(n to t)
            for (a in v.aliases(p)) if (a.length >= 3) out.add(a to t)
        }
        return out
    }

    /**
     * Transformă în legături `[[Notă]]` numele din [names] care apar ca text simplu (nu în cod, titluri, legături sau adrese).
     * [first]: doar prima apariție a fiecărui nume. [skipNames]: nume care nu se leagă (nota însăși).
     */
    fun link(text: String, names: List<Pair<String, String>>, first: Boolean, skipNames: Set<String> = emptySet(), skipFront: Boolean = true): String {
        val low = text.lowercase()
        val byLow = LinkedHashMap<String, String>()
        val ambiguous = HashSet<String>()
        for ((n, t) in names) { val k = n.lowercase(); val o = byLow[k]; if (o == null) byLow[k] = t else if (o != t) ambiguous.add(k) }
        val keep = LinkedHashMap<String, String>()
        for ((n, _) in names.sortedWith(compareBy({ -it.first.length }, { it.first.lowercase() }))) {
            val k = n.lowercase()
            if (k in skipNames || k in ambiguous || !low.contains(k)) continue
            keep.putIfAbsent(k, byLow[k]!!)
        }
        byLow.clear(); byLow.putAll(keep)
        if (byLow.isEmpty()) return text
        val alt = byLow.keys.joinToString("|") { Regex.escape(it) }
        val re = Regex("""(?<![\p{L}\p{N}_#/@])($alt)(?![\p{L}\p{N}_])""", RegexOption.IGNORE_CASE)
        val start = if (skipFront) Md.frontmatter(text).second else 0
        val lines = text.split("\n")
        val masked = Md.mask(text).split("\n")
        val used = HashSet<String>()
        val out = ArrayList<String>(lines.size)
        for ((n, line) in lines.withIndex()) {
            val m = masked[n]
            if (n < start || m.isBlank() || headRe.containsMatchIn(m)) { out.add(line); continue }
            val work = skip.replace(m) { " ".repeat(it.value.length) }
            val hits = ArrayList<MatchResult>()
            for (h in re.findAll(work)) {
                val key = h.groupValues[1].lowercase()
                if (first && key in used) continue
                used.add(key); hits.add(h)
            }
            var s = line
            for (h in hits.asReversed()) {
                val a = h.groups[1]!!.range
                val shown = s.substring(a.first, a.last + 1)
                val tgt = byLow[h.groupValues[1].lowercase()]!!
                val repl = if (shown == tgt) "[[$tgt]]" else "[[$tgt|$shown]]"
                s = s.substring(0, a.first) + repl + s.substring(a.last + 1)
            }
            out.add(s)
        }
        return out.joinToString("\n")
    }
}
