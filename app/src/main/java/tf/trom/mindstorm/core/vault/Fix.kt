package tf.trom.mindstorm.core.vault

/** Reparații pentru note aduse din alte aplicații: nume, legături, proprietăți și sintaxă specifică. */
object Fix {
    /** `rename`: mutări de fișiere; `write`: texte noi (la calea de după mutare). */
    class Plan(val rename: List<Pair<String, String>>, val write: List<Pair<String, String>>)

    private fun fences(lines: List<String>, f: (String) -> String): List<String> {
        var fence = false
        return lines.map { l -> if (l.trimStart().startsWith("```") || l.trimStart().startsWith("~~~")) { fence = !fence; l } else if (fence) l else f(l) }
    }

    fun percentDecode(s: String): String {
        val out = java.io.ByteArrayOutputStream(); var i = 0
        val b = s.toByteArray(Charsets.UTF_8)
        while (i < b.size) {
            if (b[i] == '%'.code.toByte() && i + 2 < b.size + 0 && i + 2 <= b.size - 1 + 0) {
                val h = String(b, i + 1, 2, Charsets.US_ASCII).toIntOrNull(16)
                if (h != null) { out.write(h); i += 3; continue }
            }
            out.write(b[i].toInt()); i++
        }
        return out.toString("UTF-8")
    }

    private fun normalize(p: String): String {
        val st = ArrayList<String>()
        for (s in p.split('/')) when (s) { "", "." -> {}; ".." -> if (st.isNotEmpty()) st.removeAt(st.size - 1); else -> st.add(s) }
        return st.joinToString("/")
    }

    private fun slugTag(s: String) = s.trim().replace(Regex("""\s+"""), "-")

    // ---------------- Notion ----------------

    private val notionId = Regex("""\s[0-9a-f]{32}(?=\.[A-Za-z0-9]+$|$)""")
    fun notionPath(p: String): String = p.split('/').joinToString("/") { notionId.replace(it, "").trim() }

    private val notionKeys = setOf("created", "created time", "last edited time", "last edited", "tags", "status", "date", "owner", "assign", "person", "type", "priority", "created by", "last edited by", "category", "url", "email", "phone")

    private fun notionValue(key: String, raw: String, props: ArrayList<Pair<String, String>>) {
        val k = key.trim().lowercase().replace(Regex("""\s+"""), "-")
        val v = raw.trim()
        val range = v.split("→").map { it.trim() }
        fun date(s: String): String? = Iso.human(s.replace(Regex("""\s+\d{1,2}:\d{2}\s*(?:[AP]M)?(?:\s*\(.*\))?$""", RegexOption.IGNORE_CASE), "").trim())
        val d1 = date(range[0])
        if (d1 != null) { props.add(k to d1); if (range.size > 1) date(range[1])?.let { props.add("$k-end" to it) }; return }
        if (v.contains("](") && v.contains(".md)")) {
            val names = Regex("""\[([^\]]*)]\(([^)]+)\)""").findAll(v).map { "[[" + Md.baseName(notionPath(percentDecode(it.groupValues[2]).substringAfterLast('/'))).trim() + "]]" }.toList()
            if (names.isNotEmpty()) { props.add(k to if (names.size == 1) Props.scalar(names[0]) else Props.list(names)); return }
        }
        if (k in setOf("tags", "labels", "categories")) { props.add(k to Props.list(v.split(",").map { slugTag(it) }.filter { it.isNotEmpty() })); return }
        props.add(k to Props.scalar(v))
    }

    private fun notionProps(text: String): String {
        val lines = text.split("\n")
        var i = 0; while (i < lines.size && lines[i].isBlank()) i++
        if (i >= lines.size || !lines[i].startsWith("# ")) return text
        var j = i + 1; while (j < lines.size && lines[j].isBlank() && j < i + 3) j++
        val re = Regex("""^([A-Za-z][^:\n]{0,40}):\s+(\S.*)$""")
        val got = ArrayList<Pair<String, String>>(); val start = j
        while (j < lines.size) { val m = re.matchEntire(lines[j]) ?: break; got.add(m.groupValues[1] to m.groupValues[2]); j++ }
        if (got.isEmpty() || (j < lines.size && lines[j].isNotBlank())) return text
        if (got.size < 2 && got[0].first.lowercase() !in notionKeys) return text
        val props = ArrayList<Pair<String, String>>()
        for ((k, v) in got) notionValue(k, v, props)
        val rest = lines.subList(0, start).joinToString("\n") + "\n" + lines.drop(j).joinToString("\n").trimStart('\n')
        return "---\n" + props.joinToString("") { (k, v) -> "$k: $v\n" } + "---\n" + rest
    }

    private fun notionAside(text: String): String = Regex("""(?s)<aside>\s*(.*?)\s*</aside>""").replace(text) { m ->
        "> [!note]\n" + m.groupValues[1].split("\n").joinToString("\n") { if (it.isBlank()) ">" else "> $it" } + "\n"
    }

    fun notion(v: Vault, paths: List<String>): Plan {
        val taken = HashSet<String>(); for (p in v.paths) if (p !in paths) taken.add(p.lowercase())
        val map = LinkedHashMap<String, String>()
        for (p in paths.sorted()) {
            var np = notionPath(p)
            if (np.lowercase() in taken) { val b = np.removeSuffix(".md"); var i = 2; while ("$b $i.md".lowercase() in taken) i++; np = "$b $i.md" }
            taken.add(np.lowercase()); map[p] = np
        }
        val byLower = map.mapKeys { it.key.lowercase() }
        val ren = ArrayList<Pair<String, String>>(); val wr = ArrayList<Pair<String, String>>()
        for ((p, np) in map) {
            var t = v.text(p) ?: continue
            val o = t
            t = Regex("""(?<!!)\[([^\]\n]*)]\(([^)\n]+\.md)\)""").replace(t) { m ->
                val href = percentDecode(m.groupValues[2])
                if (href.contains("://")) m.value else {
                    val dir = p.substringBeforeLast('/', "")
                    val tgt = normalize(if (dir.isEmpty()) href else "$dir/$href")
                    val to = byLower[tgt.lowercase()]
                    if (to == null) m.value else {
                        val name = Md.baseName(to); val label = m.groupValues[1].trim()
                        "[[" + name + (if (label.isEmpty() || label == name) "" else "|$label") + "]]"
                    }
                }
            }
            t = notionAside(notionProps(t))
            if (np != p) ren.add(p to np)
            if (t != o) wr.add(np to t)
        }
        return Plan(ren, wr)
    }

    // ---------------- Roam și Logseq: sintaxă în text ----------------

    private fun dateLinks(t: String): String =
        Regex("""(#?)\[\[([A-Za-z]{3,9}\.? \d{1,2}(?:st|nd|rd|th)?, \d{4})]]""").replace(t) { m -> Iso.human(m.groupValues[2])?.let { "[[$it]]" } ?: m.value }

    private fun hashTags(t: String): String = Regex("""#\[\[([^\]\n]+)]]""").replace(t) { "#" + slugTag(it.groupValues[1]) }

    fun roam(text: String, dates: Boolean = true): String {
        val lines = fences(text.split("\n")) { l0 ->
            var l = l0
            l = Regex("""\{\{\[\[TODO]]}}\s*|\{\{TODO}}\s*""").replace(l, "[ ] ")
            l = Regex("""\{\{\[\[DONE]]}}\s*|\{\{DONE}}\s*""").replace(l, "[x] ")
            l = Regex("""\{\{\[\[embed]]:\s*\(\(([^)]+)\)\)}}|\{\{embed:\s*\(\(([^)]+)\)\)}}""").replace(l) { "((" + it.groupValues[1].ifEmpty { it.groupValues[2] } + "))" }
            l = Regex("""\{\{(?:\[\[embed]]|embed):\s*\[\[([^\]]+)]]\s*}}""").replace(l) { "![[" + it.groupValues[1] + "]]" }
            l = Regex("""\^\^([^^\n]+)\^\^""").replace(l) { "==" + it.groupValues[1] + "==" }
            l = Regex("""(?<![_\w])__([^_\n]+)__(?![_\w])""").replace(l) { "*" + it.groupValues[1] + "*" }
            l = Regex("""\[([^\]\n]+)]\(\[\[([^\]]+)]]\)""").replace(l) { "[[" + it.groupValues[2] + "|" + it.groupValues[1] + "]]" }
            if (dates) l = dateLinks(l)
            hashTags(l)
        }
        return lines.joinToString("\n")
    }

    private val rp = Regex("""^([A-Za-z0-9_\-]+)::\s?(.*)$""")

    private fun logseqProps(lines: MutableList<String>): List<Pair<String, String>> {
        val got = ArrayList<Pair<String, String>>()
        var i = 0
        while (i < lines.size && lines[i].isBlank()) i++
        val first = lines.getOrNull(i)?.let { Regex("""^-\s+([A-Za-z0-9_\-]+)::\s?(.*)$""").matchEntire(it.trim()) }
        if (first != null && lines.drop(i + 1).firstOrNull()?.let { Regex("""^\s+[A-Za-z0-9_\-]+::""").containsMatchIn(it) } != false) {
            got.add(first.groupValues[1] to first.groupValues[2]); var j = i + 1
            while (j < lines.size) { val m = Regex("""^\s+([A-Za-z0-9_\-]+)::\s?(.*)$""").matchEntire(lines[j]) ?: break; got.add(m.groupValues[1] to m.groupValues[2]); j++ }
            repeat(j - i) { lines.removeAt(i) }
            return got
        }
        var j = i
        while (j < lines.size) { val m = rp.matchEntire(lines[j].trim()) ?: break; if (lines[j].trimStart().startsWith("-")) break; got.add(m.groupValues[1] to m.groupValues[2]); j++ }
        repeat(j - i) { lines.removeAt(i) }
        return got
    }

    private fun logseqFront(props: List<Pair<String, String>>): String {
        if (props.isEmpty()) return ""
        fun items(v: String): List<String> = Regex("""\[\[[^\]]*]]|[^,]+""").findAll(v).map { it.value.trim().removePrefix("[[").removeSuffix("]]").trim().trim('#') }.filter { it.isNotEmpty() }.toList()
        fun names(v: String): List<String> = items(v).map { slugTag(it) }.filter { it.isNotEmpty() }
        val b = StringBuilder("---\n")
        for ((k0, v) in props) {
            val k = k0.lowercase()
            when (k) {
                "tags" -> b.append("tags: ").append(Props.list(names(v))).append('\n')
                "alias" -> b.append("aliases: ").append(Props.list(items(v))).append('\n')
                else -> b.append(k).append(": ").append(Props.scalar(v.trim())).append('\n')
            }
        }
        return b.append("---\n").toString()
    }

    fun logseq(text: String, dates: Boolean = true): String {
        val src = text.replace("\r\n", "\n").split("\n").toMutableList()
        val front = logseqFront(logseqProps(src))
        val out = ArrayList<String>()
        var fence = false
        var logbook = false
        var block = ""   // în curs: QUOTE / SRC
        var bullet = ""
        var bulletInd = ""
        for (l0 in src) {
            val tl = l0.trimStart()
            if (tl.startsWith("```") || tl.startsWith("~~~")) fence = !fence
            if (fence || tl.startsWith("```") ) { out.add(l0); continue }
            if (tl.startsWith(":LOGBOOK:")) { logbook = true; continue }
            if (logbook) { if (tl.startsWith(":END:")) logbook = false; continue }
            val ind = l0.substring(0, l0.length - tl.length)
            val bm = Regex("""^([-*+]\s+)?#\+BEGIN_(QUOTE|SRC|NOTE|TIP|WARNING|IMPORTANT|CAUTION)\s*(\S*)$""", RegexOption.IGNORE_CASE).matchEntire(tl)
            if (bm != null) {
                block = bm.groupValues[2].uppercase(); bullet = bm.groupValues[1]; bulletInd = ind
                when (block) {
                    "QUOTE" -> if (bullet.isEmpty()) out.add("")
                    "SRC" -> out.add(ind + bullet + "```" + bm.groupValues[3])
                    else -> out.add(ind + bullet + "> [!" + block.lowercase() + "]")
                }
                continue
            }
            if (Regex("""^#\+END_(QUOTE|SRC|NOTE|TIP|WARNING|IMPORTANT|CAUTION)$""", RegexOption.IGNORE_CASE).matches(tl)) { out.add(if (block == "SRC") ind + (if (bullet.isEmpty()) "" else " ".repeat(bullet.length)) + "```" else ""); block = ""; bullet = ""; continue }
            if (block == "SRC") { out.add(l0); continue }
            if (block.isNotEmpty()) {
                if (block == "QUOTE" && bullet.isNotEmpty()) { out.add(bulletInd + bullet + "> " + tl); bullet = "" } else out.add(ind + "> " + tl)
                continue
            }
            val sd = Regex("""^(SCHEDULED|DEADLINE):\s*<(\d{4}-\d{2}-\d{2})[^>]*>\s*$""").matchEntire(tl)
            if (sd != null && out.isNotEmpty()) { out[out.size - 1] = out.last() + (if (sd.groupValues[1] == "SCHEDULED") " ⏳ " else " 📅 ") + sd.groupValues[2]; continue }
            val idm = Regex("""^id::\s*([0-9a-fA-F\-]{36})\s*$""").matchEntire(tl)
            if (idm != null) { if (out.isNotEmpty()) out[out.size - 1] = out.last().trimEnd() + " ^" + idm.groupValues[1]; continue }
            if (Regex("""^collapsed::\s*(true|false)\s*$""").matches(tl)) continue
            var l = l0
            val tm = Regex("""^(\s*[-*+]\s+)(TODO|DOING|NOW|LATER|DONE|CANCELED|CANCELLED|WAITING|IN-PROGRESS)\s+(.*)$""").matchEntire(l)
            if (tm != null) {
                val box = when (tm.groupValues[2]) { "DONE" -> "[x]"; "DOING", "NOW", "IN-PROGRESS" -> "[/]"; "CANCELED", "CANCELLED" -> "[-]"; else -> "[ ]" }
                var rest = tm.groupValues[3]
                val pri = Regex("""\[#([ABC])]\s*""").find(rest)
                var emoji = ""
                if (pri != null) { emoji = when (pri.groupValues[1]) { "A" -> " ⏫"; "B" -> " 🔼"; else -> " 🔽" }; rest = rest.removeRange(pri.range).trim() }
                l = tm.groupValues[1] + box + " " + rest + emoji
            }
            l = Regex("""\{\{embed\s+\[\[([^\]]+)]]\s*}}""").replace(l) { "![[" + it.groupValues[1] + "]]" }
            l = Regex("""\{\{embed\s+\(\(([^)]+)\)\)\s*}}""").replace(l) { "![[#^" + it.groupValues[1] + "]]" }
            if (dates) l = dateLinks(l)
            out.add(hashTags(l))
        }
        return front + out.joinToString("\n")
    }

    /** `2025_01_18.md` → `2025-01-18.md`; `a___b.md` → `a/b.md`. */
    fun logseqPath(p: String): String {
        var q = p.split('/').joinToString("/") { Regex("""^(\d{4})_(\d{2})_(\d{2})(\.md)$""").replace(it) { m -> m.groupValues[1] + "-" + m.groupValues[2] + "-" + m.groupValues[3] + m.groupValues[4] } }
        val base = q.substringAfterLast('/'); val dir = q.substringBeforeLast('/', "")
        if (base.contains("___")) q = (if (dir.isEmpty()) "" else "$dir/") + base.replace("___", "/")
        return q
    }

    // ---------------- Joplin ----------------

    private val joplinKey = Regex("""^[a-z_]+:\s?.*$""")

    private class Jop(val title: String, val body: String, val meta: Map<String, String>)

    private fun joplinParse(t: String): Jop? {
        val lines = t.trimEnd('\n').split("\n")
        var k = lines.size - 1
        while (k >= 0 && joplinKey.matches(lines[k])) k--
        val meta = lines.subList(k + 1, lines.size)
        if (k < 1 || lines[k].isNotBlank() || meta.none { it.startsWith("id:") || it.startsWith("parent_id:") || it.startsWith("type_:") }) return null
        val m = LinkedHashMap<String, String>(); for (l in meta) { m[l.substringBefore(':').trim()] = l.substringAfter(':').trim() }
        val head = lines.subList(0, k)
        val title = head[0].trim()
        return Jop(title, head.drop(1).joinToString("\n").trim('\n'), m)
    }

    fun joplin(v: Vault, paths: List<String>): Plan {
        val parsed = paths.associateWith { p -> v.text(p)?.let { joplinParse(it) } }
        val titles = parsed.values.filterNotNull().mapNotNull { j -> j.meta["id"]?.let { it to j.title } }.toMap()
        val wr = ArrayList<Pair<String, String>>()
        for (p in paths) {
            val t = v.text(p) ?: continue
            val j = parsed[p]
            var out = if (j == null) t else {
                val props = ArrayList<Pair<String, String>>()
                j.meta["created_time"]?.let { Iso.parse(it).first.takeIf { d -> d.isNotEmpty() } }?.let { props.add("created" to it) }
                j.meta["updated_time"]?.let { Iso.parse(it).first.takeIf { d -> d.isNotEmpty() } }?.let { props.add("updated" to it) }
                j.meta["source_url"]?.takeIf { it.isNotEmpty() }?.let { props.add("source" to Props.scalar(it)) }
                j.meta["author"]?.takeIf { it.isNotEmpty() }?.let { props.add("author" to Props.scalar(it)) }
                if (j.meta["is_todo"] == "1") { props.add("todo" to "true"); j.meta["todo_due"]?.let { Iso.parse(it).first }?.takeIf { it.isNotEmpty() }?.let { props.add("due" to it) }; if (j.meta["todo_completed"].orEmpty().let { it.isNotEmpty() && it != "0" }) props.add("done" to "true") }
                val lat = j.meta["latitude"]?.toDoubleOrNull() ?: 0.0; val lon = j.meta["longitude"]?.toDoubleOrNull() ?: 0.0
                if (lat != 0.0 || lon != 0.0) props.add("location" to Props.scalar("$lat, $lon"))
                (if (props.isEmpty()) "" else "---\n" + props.joinToString("") { (a, b) -> "$a: $b\n" } + "---\n") + "# " + j.title + "\n\n" + j.body + "\n"
            }
            out = Regex("""(?<!!)\[([^\]\n]*)]\(:/([0-9a-f]{32})\)""").replace(out) { m ->
                val title = titles[m.groupValues[2]]
                if (title == null) m.value else "[[" + Names.file(title) + (if (m.groupValues[1].isBlank() || m.groupValues[1] == title) "" else "|" + m.groupValues[1]) + "]]"
            }
            if (out != t) wr.add(p to out)
        }
        return Plan(emptyList(), wr)
    }

    // ---------------- Bear, Zettlr, Foam ----------------

    fun bear(text: String): String {
        var t = Regex("""\n*<!--\s*\{"[^\n]*}\s*-->\s*$""").replace(text, "\n")
        val lines = fences(t.split("\n")) { l ->
            var x = Regex("""(?<![\p{L}\p{N}_/])#([\p{L}\p{N}][^#\n]*?[\p{L}\p{N}])#(?![\p{L}\p{N}])""").replace(l) { m -> "#" + slugTag(m.groupValues[1]) }
            x = Regex("""::([^:\n]+)::""").replace(x) { "==" + it.groupValues[1] + "==" }
            x
        }
        return lines.joinToString("\n")
    }

    fun foam(text: String): String =
        Regex("""\n?\[//begin]: # "Autogenerated link references[^\n]*"\n.*?\[//end]: # "Autogenerated link references"\n?""", RegexOption.DOT_MATCHES_ALL).replace(text, "\n").trimEnd('\n') + "\n"

    fun zettlr(v: Vault, paths: List<String>): Plan {
        val ids = HashMap<String, String>()
        for (p in v.paths) {
            Regex("""^(\d{8,14})(?=\s|\.|-|_)""").find(Md.baseName(p))?.let { ids.putIfAbsent(it.groupValues[1], p) }
            val x = v.text(p) ?: continue
            Regex("""(?:@ID:|^id:)\s*(\d{8,14})""", RegexOption.MULTILINE).find(x)?.let { ids.putIfAbsent(it.groupValues[1], p) }
        }
        val wr = ArrayList<Pair<String, String>>()
        for (p in paths) {
            val t = v.text(p) ?: continue
            var out = Regex("""(?<!!)\[\[(\d{8,14})(?:\|([^\]]*))?]]""").replace(t) { m ->
                val to = ids[m.groupValues[1]]
                if (to == null || to == p && false) m.value else { val n = Md.baseName(to); val l = m.groupValues[2]; "[[" + n + (if (l.isNotEmpty()) "|$l" else "") + "]]" }
            }
            val (props, start) = Md.frontmatter(out)
            val kw = props["keywords"]
            if (kw != null && props["tags"] == null) {
                val items = when (kw) { is List<*> -> kw.map { it.toString() }; else -> kw.toString().split(",").map { it.trim() } }.map { slugTag(it) }.filter { it.isNotEmpty() }
                out = Props.remove(Props.set(out, "tags", Props.list(items)), "keywords")
            }
            if (out != t) wr.add(p to out)
        }
        return Plan(emptyList(), wr)
    }
}
