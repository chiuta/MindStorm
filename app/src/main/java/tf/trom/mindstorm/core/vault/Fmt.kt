package tf.trom.mindstorm.core.vault

/** Rezultatul unei operații de editare: textul nou și selecția (indici în text). */
data class Ed(val text: String, val s: Int, val e: Int)

/**
 * Operații de editare pe text (formatare, titluri, liste, apeluri, cuprins, note de subsol, legături).
 * Indicii s/e sunt poziții în text; operațiile lucrează pe liniile atinse de selecție.
 */
object Fmt {
    fun lineStart(t: String, i: Int): Int = if (i <= 0) 0 else t.lastIndexOf('\n', minOf(i, t.length) - 1) + 1
    fun lineEnd(t: String, i: Int): Int { val k = t.indexOf('\n', i.coerceIn(0, t.length)); return if (k < 0) t.length else k }

    /** Blocul de linii atinse de selecție: (început, sfârșit fără \n). O selecție care se termină chiar după un \n nu intră în linia următoare. */
    fun block(t: String, s: Int, e: Int): Pair<Int, Int> {
        var end = e
        if (e > s && e > 0 && t[e - 1] == '\n') end = e - 1
        return lineStart(t, s) to lineEnd(t, end)
    }

    fun mapLines(t: String, s: Int, e: Int, f: (String, Int) -> String): Ed {
        val (a, b) = block(t, s, e)
        val out = t.substring(a, b).split("\n").mapIndexed { i, l -> f(l, i) }.joinToString("\n")
        return Ed(t.substring(0, a) + out + t.substring(b), a, a + out.length)
    }

    fun insert(t: String, s: Int, e: Int, str: String): Ed = Ed(t.substring(0, s) + str + t.substring(e), s + str.length, s + str.length)

    /** Pune/scoate o pereche de semne în jurul selecției (fără selecție: inserează perechea și așază cursorul între ele). */
    fun wrap(t: String, s: Int, e: Int, l: String, r: String = l): Ed {
        if (s == e) return Ed(t.substring(0, s) + l + r + t.substring(e), s + l.length, s + l.length)
        val sel = t.substring(s, e)
        val italicInBold = l == "*" && r == "*" && sel.startsWith("**") && sel.endsWith("**") && !sel.startsWith("***")
        if (!italicInBold && sel.length >= l.length + r.length && sel.startsWith(l) && sel.endsWith(r)) {
            val inner = sel.substring(l.length, sel.length - r.length)
            return Ed(t.substring(0, s) + inner + t.substring(e), s, s + inner.length)
        }
        if (!italicInBold && s >= l.length && e + r.length <= t.length && t.substring(s - l.length, s) == l && t.substring(e, e + r.length) == r) {
            return Ed(t.substring(0, s - l.length) + sel + t.substring(e + r.length), s - l.length, e - l.length)
        }
        return Ed(t.substring(0, s) + l + sel + r + t.substring(e), s + l.length, e + l.length)
    }

    /** Scoate semnele de formatare (**, *, ~~, ==, `, %%, $) din selecție, sau din linia curentă. */
    fun clearFormat(t: String, s: Int, e: Int): Ed {
        val (a, b) = if (s == e) (lineStart(t, s) to lineEnd(t, s)) else (s to e)
        val out = t.substring(a, b).replace(Regex("""\*\*|~~|==|%%|`|\*(?=\S)|(?<=\S)\*"""), "")
        return Ed(t.substring(0, a) + out + t.substring(b), a, a + out.length)
    }

    private val reHead = Regex("""^(\s{0,3})(#{1,6})\s+(.*)$""")

    /** Nivelul titlului liniei (1–6) sau 0. */
    fun headingLevel(line: String): Int = reHead.matchEntire(line)?.groupValues?.get(2)?.length ?: 0

    /** Fixează nivelul titlului (0 = text obișnuit) pe liniile selectate. */
    fun setHeading(t: String, s: Int, e: Int, level: Int): Ed {
        val lv = level.coerceIn(0, 6)
        return mapLines(t, s, e) { l, _ ->
            val plain = reHead.matchEntire(l)?.groupValues?.get(3) ?: l
            if (lv == 0 || plain.isBlank()) plain else "#".repeat(lv) + " " + plain
        }
    }

    /** delta < 0: titlu mai important (mai puține #); delta > 0: mai puțin important. Liniile care nu sunt titluri rămân. */
    fun shiftHeading(t: String, s: Int, e: Int, delta: Int): Ed = mapLines(t, s, e) { l, _ ->
        val m = reHead.matchEntire(l)
        if (m == null) l else {
            val n = m.groupValues[2].length + delta
            if (n < 1) m.groupValues[3] else "#".repeat(minOf(n, 6)) + " " + m.groupValues[3]
        }
    }

    private val reTask = Regex("""^(\s*)[-*+]\s+\[.]\s+""")
    private val reBullet = Regex("""^(\s*)[-*+]\s+(?!\[.]\s)""")
    private val reNum = Regex("""^(\s*)\d+[.)]\s+""")
    private val reQuote = Regex("""^(\s*)>\s?""")

    private fun stripList(l: String): String {
        for (re in listOf(reTask, reBullet, reNum)) re.find(l)?.let { return it.groupValues[1] + l.substring(it.value.length) }
        return l
    }

    /** kind: "bullet", "number" sau "check". Dacă toate liniile nevide au deja marcajul, îl scoate. */
    fun toggleList(t: String, s: Int, e: Int, kind: String): Ed {
        val (a, b) = block(t, s, e)
        val ls = t.substring(a, b).split("\n").filter { it.isNotBlank() }
        val re = when (kind) { "number" -> reNum; "check" -> reTask; else -> reBullet }
        val all = ls.isNotEmpty() && ls.all { re.containsMatchIn(it) }
        var n = 0
        return mapLines(t, s, e) { l, _ ->
            if (l.isBlank()) l else {
                val base = stripList(l)
                if (all) base else {
                    val ind = base.takeWhile { it == ' ' || it == '\t' }
                    val rest = base.substring(ind.length)
                    n++
                    when (kind) { "number" -> "$ind$n. $rest"; "check" -> "$ind- [ ] $rest"; else -> "$ind- $rest" }
                }
            }
        }
    }

    fun toggleQuote(t: String, s: Int, e: Int): Ed {
        val (a, b) = block(t, s, e)
        val ls = t.substring(a, b).split("\n")
        val all = ls.isNotEmpty() && ls.all { reQuote.containsMatchIn(it) }
        return mapLines(t, s, e) { l, _ -> if (all) l.replaceFirst(reQuote, "$1") else "> $l" }
    }

    fun codeBlock(t: String, s: Int, e: Int, lang: String): Ed {
        val (a, b) = block(t, s, e)
        val body = t.substring(a, b)
        val open = "```" + lang + "\n"
        val ins = open + (if (body.isEmpty()) "\n" else body + "\n") + "```"
        val nt = t.substring(0, a) + ins + t.substring(b)
        return if (body.isEmpty()) Ed(nt, a + open.length, a + open.length) else Ed(nt, a + open.length, a + open.length + body.length)
    }

    fun horizontalRule(t: String, s: Int): Ed {
        val at = lineEnd(t, s)
        val ins = "\n\n---\n"
        return Ed(t.substring(0, at) + ins + t.substring(at), at + ins.length, at + ins.length)
    }

    val calloutTypes = listOf("note", "abstract", "info", "todo", "tip", "success", "question", "warning", "failure", "danger", "bug", "example", "quote")

    /** Transformă liniile selectate (sau linia curentă) într-un apel „> [!tip]- Titlu”. fold: "", "+" sau "-". */
    fun callout(t: String, s: Int, e: Int, type: String, title: String = "", fold: String = ""): Ed {
        val (a, b) = block(t, s, e)
        val body = t.substring(a, b).split("\n").map { it.replaceFirst(reQuote, "") }.filter { it.isNotBlank() }
        val head = "> [!" + type.lowercase() + "]" + fold + (if (title.isBlank()) "" else " " + title.trim())
        val out = (listOf(head) + body.map { "> $it" }).joinToString("\n")
        val nt = t.substring(0, a) + out + t.substring(b)
        return Ed(nt, a + out.length, a + out.length)
    }

    /** Scoate apelul: elimină linia „[!tip]” și marcajul „>” de pe restul. */
    fun unCallout(t: String, s: Int, e: Int): Ed {
        val (a, b) = block(t, s, e)
        val ls = t.substring(a, b).split("\n").filter { !Regex("""^\s*>\s*\[!.+]""").containsMatchIn(it) }.map { it.replaceFirst(reQuote, "") }
        val out = ls.joinToString("\n")
        return Ed(t.substring(0, a) + out + t.substring(b), a, a + out.length)
    }

    const val TOC_A = "<!-- toc -->"
    const val TOC_B = "<!-- /toc -->"

    private fun cleanHeading(h: String): String = h.replace(Regex("""\[\[|]]|[#^|\[\]]"""), "").replace("**", "").replace("`", "").replace("==", "").trim()

    private fun slug(h: String): String = cleanHeading(h).lowercase().replace(Regex("""[^\p{L}\p{N}\s\-]"""), "").trim().replace(Regex("""\s+"""), "-")

    /** Cuprinsul (listă de legături către titluri), între marcajele <!-- toc -->. style: "wiki" sau "md". null = nu există titluri. */
    fun toc(t: String, at: Int, maxLevel: Int = 3, style: String = "wiki"): Ed? {
        val hs = Md.parse(t).headings
        if (hs.isEmpty()) return null
        val ones = hs.count { it.level == 1 }
        val lo = if (ones == 1) 2 else hs.minOf { it.level }
        val items = hs.filter { it.level in lo..maxLevel.coerceIn(lo, 6) }
        if (items.isEmpty()) return null
        val list = items.joinToString("\n") { h ->
            val ind = "  ".repeat(h.level - lo)
            val c = cleanHeading(h.text)
            if (style == "md") "$ind- [$c](#${slug(h.text)})" else "$ind- [[#$c]]"
        }
        val block = TOC_A + "\n" + list + "\n" + TOC_B
        val i = t.indexOf(TOC_A)
        val j = t.indexOf(TOC_B)
        if (i >= 0 && j > i) {
            val nt = t.substring(0, i) + block + t.substring(j + TOC_B.length)
            return Ed(nt, i + block.length, i + block.length)
        }
        val ls = lineStart(t, at)
        val ins = block + "\n"
        return Ed(t.substring(0, ls) + ins + t.substring(ls), ls + ins.length, ls + ins.length)
    }

    private val reNumbering = Regex("""^\d+(\.\d+)*\.?\s+""")

    /** Numerotează titlurile (1, 1.1, 1.1.1); un singur H1 rămâne nenumerotat. remove = scoate numerotarea. */
    fun numberHeadings(t: String, remove: Boolean = false): String {
        val hs = Md.parse(t).headings
        if (hs.isEmpty()) return t
        val ones = hs.count { it.level == 1 }
        val lo = if (ones == 1) 2 else hs.minOf { it.level }
        val lines = t.split("\n").toMutableList()
        val c = IntArray(8)
        for (h in hs) {
            val raw = lines[h.line]
            val m = reHead.matchEntire(raw) ?: continue
            val txt = m.groupValues[3].replaceFirst(reNumbering, "")
            if (h.level < lo) { lines[h.line] = m.groupValues[2] + " " + txt; continue }
            if (remove) { lines[h.line] = m.groupValues[2] + " " + txt; continue }
            c[h.level]++
            for (k in h.level + 1..7) c[k] = 0
            val num = (lo..h.level).joinToString(".") { maxOf(1, c[it]).toString() }
            lines[h.line] = m.groupValues[2] + " " + num + " " + txt
        }
        return lines.joinToString("\n")
    }

    private val reRef = Regex("""\[\^([^\]\s]+)](?!:)""")
    private val reDef = Regex("""^\[\^([^\]\s]+)]:\s?(.*)$""")

    /** Notă de subsol nouă: referința [^n] la cursor și definiția „[^n]: ” la sfârșitul notei. */
    fun footnoteNew(t: String, s: Int, e: Int): Ed {
        val n = (Regex("""\[\^(\d+)]""").findAll(t).map { it.groupValues[1].toInt() }.maxOrNull() ?: 0) + 1
        val withRef = t.substring(0, e) + "[^$n]" + t.substring(e)
        val trimmed = withRef.trimEnd('\n')
        val last = trimmed.substringAfterLast('\n')
        val sep = if (reDef.containsMatchIn(last)) "\n" else "\n\n"
        val nt = trimmed + sep + "[^$n]: "
        return Ed(nt, nt.length, nt.length)
    }

    /** Renumerotează notele de subsol în ordinea apariției și strânge definițiile la sfârșit. */
    fun footnotesRenumber(t: String): String {
        val order = LinkedHashMap<String, Int>()
        val lines = t.split("\n")
        val body = ArrayList<String>()
        val defs = LinkedHashMap<String, MutableList<String>>()
        var cur: String? = null
        for (l in lines) {
            val d = reDef.matchEntire(l)
            if (d != null) { cur = d.groupValues[1]; defs[cur] = mutableListOf(d.groupValues[2]); continue }
            if (cur != null && (l.startsWith("    ") || l.startsWith("\t"))) { defs[cur]!!.add(l.trim()); continue }
            if (cur != null && l.isBlank()) { continue }
            cur = null
            body.add(l)
        }
        for (l in body) for (m in reRef.findAll(l)) if (!order.containsKey(m.groupValues[1])) order[m.groupValues[1]] = order.size + 1
        if (order.isEmpty() && defs.isEmpty()) return t
        val fixed = body.map { l -> reRef.replace(l) { m -> "[^" + (order[m.groupValues[1]] ?: m.groupValues[1]) + "]" } }
        val sb = StringBuilder(fixed.joinToString("\n").trimEnd('\n'))
        sb.append("\n")
        val written = HashSet<String>()
        for ((old, n) in order) { defs[old]?.let { sb.append("\n[^$n]: ").append(it.joinToString("\n    ")); written.add(old) } }
        for ((old, v) in defs) if (old !in written) sb.append("\n[^").append(old).append("]: ").append(v.joinToString("\n    "))
        return sb.toString().trimEnd('\n') + "\n"
    }

    /** ^[text în linie] devine [^n] cu definiție la sfârșit. */
    fun inlineFootnotes(t: String): String {
        val re = Regex("""\^\[([^\]\n]+)]""")
        if (!re.containsMatchIn(t)) return t
        var n = (Regex("""\[\^(\d+)]""").findAll(t).map { it.groupValues[1].toInt() }.maxOrNull() ?: 0)
        val defs = ArrayList<String>()
        val body = re.replace(t) { m -> n++; defs.add("[^$n]: " + m.groupValues[1]); "[^$n]" }
        return body.trimEnd('\n') + "\n\n" + defs.joinToString("\n") + "\n"
    }

    /** Aplică [f] doar în afara codului (``` și `…`), a comentariilor %%…%% și a front matter-ului. */
    private fun maskedMatches(t: String, re: Regex): List<MatchResult> = re.findAll(Md.mask(t)).toList()

    private fun replaceMasked(t: String, re: Regex, f: (MatchResult) -> String): String {
        val ms = maskedMatches(t, re)
        if (ms.isEmpty()) return t
        val sb = StringBuilder()
        var p = 0
        for (m in ms) { sb.append(t, p, m.range.first).append(f(m)); p = m.range.last + 1 }
        sb.append(t, p, t.length)
        return sb.toString()
    }

    private fun encodeSpaces(s: String) = s.replace(" ", "%20")

    /** [[Notă|alias]] → [alias](Notă.md), [[Notă#Titlu]] → [Notă](Notă.md#Titlu); încorporările rămân. */
    fun wikiToMd(t: String): String = replaceMasked(t, Regex("""(?<!!)\[\[([^\[\]\n]+)]]""")) { m ->
        val inner = m.groupValues[1]
        val bar = inner.indexOf('|')
        val core = if (bar >= 0) inner.substring(0, bar) else inner
        val alias = if (bar >= 0) inner.substring(bar + 1).trim() else ""
        val hash = core.indexOf('#')
        val target = (if (hash >= 0) core.substring(0, hash) else core).trim()
        val head = if (hash >= 0) core.substring(hash) else ""
        val text = alias.ifBlank { target.ifBlank { core.trim() } }
        "[" + text + "](" + encodeSpaces(target) + (if (target.isBlank()) "" else ".md") + encodeSpaces(head) + ")"
    }

    /** [text](Notă.md#Titlu) → [[Notă#Titlu|text]]; legăturile web și imaginile rămân. */
    fun mdToWiki(t: String): String = replaceMasked(t, Regex("""(?<!!)\[([^\]\n]*)]\(([^)\s]+)\)""")) { m ->
        val text = m.groupValues[1]
        val dest = m.groupValues[2]
        if (dest.contains("://") || dest.startsWith("mailto:")) m.value else {
            val dec = dest.replace("%20", " ")
            val hash = dec.indexOf('#')
            val path = (if (hash >= 0) dec.substring(0, hash) else dec).removeSuffix(".md")
            val head = if (hash >= 0) dec.substring(hash) else ""
            val name = path.ifBlank { "" }
            "[[" + name + head + (if (text.isBlank() || text == name) "" else "|$text") + "]]"
        }
    }

    /** Adresele web goale devin legături [gazdă](adresă). */
    fun linkUrls(t: String): String = replaceMasked(t, Regex("""(?<![\(\[<"'=])\bhttps?://[^\s)>\]]+""")) { m ->
        val u = m.value.trimEnd('.', ',', ';', ':', '!', '?')
        val rest = m.value.substring(u.length)
        val host = u.substringAfter("://").substringBefore('/').removePrefix("www.")
        "[$host]($u)$rest"
    }
}
