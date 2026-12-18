package tf.trom.mindstorm.core.vault

/** Unelte pe linii și text: sortare, litere mari/mici, reflow, ghilimele tipografice, linter, fragmente cu variabile. */
object TextOps {
    private fun chunks(s: String): List<String> {
        val out = ArrayList<String>()
        val sb = StringBuilder()
        var dig = false
        var first = true
        for (ch in s) {
            val d = ch in '0'..'9'
            if (!first && d != dig) { out.add(sb.toString()); sb.setLength(0) }
            dig = d; first = false
            sb.append(ch)
        }
        if (sb.isNotEmpty()) out.add(sb.toString())
        return out
    }

    private fun numCmp(p: String, q: String): Int {
        val x = p.trimStart('0'); val y = q.trimStart('0')
        return if (x.length != y.length) x.length.compareTo(y.length) else x.compareTo(y)
    }

    /** Ordine „naturală”: fără diferență între litere mari/mici, numerele după valoare (2 < 10). */
    fun natCmp(x: String, y: String): Int {
        val a = chunks(x.lowercase()); val b = chunks(y.lowercase())
        for (i in 0 until minOf(a.size, b.size)) {
            val p = a[i]; val q = b[i]
            val pn = p[0] in '0'..'9'; val qn = q[0] in '0'..'9'
            val c = if (pn && qn) numCmp(p, q) else p.compareTo(q)
            if (c != 0) return c
        }
        return a.size.compareTo(b.size)
    }

    private fun blockEd(t: String, s: Int, e: Int, f: (List<String>) -> List<String>): Ed {
        val (a, b) = Fmt.block(t, s, e)
        val out = f(t.substring(a, b).split("\n")).joinToString("\n")
        return Ed(t.substring(0, a) + out + t.substring(b), a, a + out.length)
    }

    fun sortLines(t: String, s: Int, e: Int, desc: Boolean = false): Ed = blockEd(t, s, e) { ls ->
        val sorted = ls.sortedWith(Comparator { x, y -> natCmp(x, y) })
        if (desc) sorted.reversed() else sorted
    }

    fun uniqueLines(t: String, s: Int, e: Int): Ed = blockEd(t, s, e) { ls -> val seen = HashSet<String>(); ls.filter { seen.add(it) } }
    fun reverseLines(t: String, s: Int, e: Int): Ed = blockEd(t, s, e) { ls -> ls.reversed() }
    fun trimLines(t: String, s: Int, e: Int): Ed = blockEd(t, s, e) { ls -> ls.map { it.trimEnd() } }
    fun removeBlank(t: String, s: Int, e: Int): Ed = blockEd(t, s, e) { ls -> ls.filter { it.isNotBlank() } }
    fun joinLines(t: String, s: Int, e: Int): Ed = blockEd(t, s, e) { ls -> listOf(ls.map { it.trim() }.filter { it.isNotEmpty() }.joinToString(" ")) }

    fun splitSentences(t: String, s: Int, e: Int): Ed = blockEd(t, s, e) { ls ->
        ls.flatMap { l -> l.split(Regex("""(?<=[.!?…])\s+(?=\S)""")) }
    }

    fun duplicateLine(t: String, s: Int, e: Int): Ed {
        val (a, b) = Fmt.block(t, s, e)
        val body = t.substring(a, b)
        val nt = t.substring(0, b) + "\n" + body + t.substring(b)
        return Ed(nt, b + 1, b + 1 + body.length)
    }

    fun deleteLine(t: String, s: Int, e: Int): Ed {
        val (a, b) = Fmt.block(t, s, e)
        return if (b < t.length) Ed(t.substring(0, a) + t.substring(b + 1), a, a)
        else if (a > 0) Ed(t.substring(0, a - 1), a - 1, a - 1)
        else Ed("", 0, 0)
    }

    private fun isWord(c: Char) = c.isLetterOrDigit() || c == '_'

    /** kind: upper, lower, title, sentence. Fără selecție lucrează pe cuvântul de la cursor. */
    fun changeCase(t: String, s: Int, e: Int, kind: String): Ed {
        var a = s; var b = e
        if (a == b) {
            while (a > 0 && isWord(t[a - 1])) a--
            while (b < t.length && isWord(t[b])) b++
            if (a == b) return Ed(t, s, e)
        }
        val src = t.substring(a, b)
        val out = when (kind) {
            "upper" -> src.uppercase()
            "lower" -> src.lowercase()
            "title" -> {
                val sb = StringBuilder(); var start = true
                for (ch in src.lowercase()) { sb.append(if (start && ch.isLetter()) ch.uppercaseChar() else ch); start = !isWord(ch) && ch != '\'' }
                sb.toString()
            }
            else -> {
                val sb = StringBuilder(); var start = true
                for (ch in src.lowercase()) {
                    if (start && ch.isLetter()) { sb.append(ch.uppercaseChar()); start = false } else { sb.append(ch); if (ch == '.' || ch == '!' || ch == '?' || ch == '\n') start = true }
                }
                sb.toString()
            }
        }
        return Ed(t.substring(0, a) + out + t.substring(b), a, a + out.length)
    }

    private val reItem = Regex("""^(\s*)([-*+]|\d+[.)])\s+(.*)$""")
    private val reQ = Regex("""^(\s*>\s?)(.*)$""")

    private fun isFence(l: String) = l.trimStart().startsWith("```") || l.trimStart().startsWith("~~~")

    private fun wordsWrap(prefix: String, indent: String, words: List<String>, width: Int?): List<String> {
        if (words.isEmpty()) return listOf(prefix.trimEnd())
        if (width == null) return listOf(prefix + words.joinToString(" "))
        val out = ArrayList<String>()
        var cur = StringBuilder(prefix)
        var has = false
        for (w in words) {
            if (has && cur.length + 1 + w.length > width) { out.add(cur.toString()); cur = StringBuilder(indent); has = false }
            if (has) cur.append(' ')
            cur.append(w); has = true
        }
        out.add(cur.toString())
        return out
    }

    /** Refă rândurile paragrafelor: width = lățimea maximă, sau null = un paragraf pe o singură linie. Codul, titlurile, tabelele rămân. */
    fun reflow(text: String, width: Int?): String {
        val (_, start) = Md.frontmatter(text)
        val ls = text.split("\n")
        val out = ArrayList<String>()
        for (i in 0 until start) out.add(ls[i])
        var prefix = ""; var indent = ""; var words = ArrayList<String>(); var open = false
        var fence = false
        fun flush() { if (open) { out.addAll(wordsWrap(prefix, indent, words, width)); open = false; words = ArrayList() } }
        for (i in start until ls.size) {
            val l = ls[i]
            if (isFence(l)) { flush(); fence = !fence; out.add(l); continue }
            if (fence) { out.add(l); continue }
            val trimmed = l.trim()
            if (trimmed.isEmpty() || trimmed.startsWith("#") || trimmed.startsWith("|") || trimmed.startsWith("<!--") || Regex("""^(-{3,}|\*{3,}|_{3,})$""").matches(trimmed) || Regex("""^\[\^[^\]]+]:""").containsMatchIn(trimmed)) {
                flush(); out.add(l); continue
            }
            val item = reItem.matchEntire(l)
            val q = reQ.matchEntire(l)
            if (item != null) {
                flush()
                val lead = item.groupValues[1] + item.groupValues[2] + " "
                prefix = lead; indent = " ".repeat(lead.length); open = true
                words = ArrayList(item.groupValues[3].trim().split(Regex("""\s+""")).filter { it.isNotEmpty() })
            } else if (q != null) {
                if (open && prefix != q.groupValues[1]) flush()
                if (!open) { prefix = q.groupValues[1]; indent = q.groupValues[1]; open = true }
                words.addAll(q.groupValues[2].trim().split(Regex("""\s+""")).filter { it.isNotEmpty() })
            } else {
                if (!open) { prefix = l.takeWhile { it == ' ' || it == '\t' }; indent = prefix; open = true }
                words.addAll(trimmed.split(Regex("""\s+""")).filter { it.isNotEmpty() })
            }
        }
        flush()
        return out.joinToString("\n")
    }

    fun quotePair(lang: String): List<String> = when (lang) {
        "ro", "pl", "hr", "sr", "mk" -> listOf("„", "”", "«", "»")
        "de", "cs", "sk" -> listOf("„", "“", "‚", "‘")
        "fr" -> listOf("«\u00A0", "\u00A0»", "‹\u00A0", "\u00A0›")
        "es", "it" -> listOf("«", "»", "“", "”")
        "hu" -> listOf("„", "”", "»", "«")
        "ru", "uk", "bg" -> listOf("«", "»", "„", "“")
        else -> listOf("“", "”", "‘", "’")
    }

    private val protectedRe = Regex("""`[^`\n]*`|!?\[\[[^\]\n]*]]|]\([^)\n]*\)|https?://[^\s)>\]]+|<[^>\n]+>""")

    private fun typoSegment(s: String, q: List<String>): String {
        val sb = StringBuilder()
        var i = 0
        while (i < s.length) {
            val c = s[i]
            val prev = if (i == 0) ' ' else s[i - 1]
            val opening = i == 0 || prev.isWhitespace() || prev in "([{—–\u00A0" || prev == '„' || prev == '«'
            when {
                s.startsWith("...", i) -> { sb.append('…'); i += 3 }
                s.startsWith("---", i) -> { sb.append('—'); i += 3 }
                s.startsWith("--", i) -> { sb.append('–'); i += 2 }
                c == '"' -> { sb.append(if (opening) q[0] else q[1]); i++ }
                c == '\'' -> {
                    val next = if (i + 1 < s.length) s[i + 1] else ' '
                    if (prev.isLetterOrDigit() && next.isLetterOrDigit()) sb.append('’') else sb.append(if (opening) q[2] else q[3])
                    i++
                }
                else -> { sb.append(c); i++ }
            }
        }
        return sb.toString()
    }

    /** Ghilimele, linii și puncte de suspensie tipografice, după limbă; straight = revenire la semnele simple. Codul și adresele rămân. */
    fun typography(text: String, lang: String, straight: Boolean = false): String {
        if (straight) {
            return text.replace("“", "\"").replace("”", "\"").replace("„", "\"").replace("‘", "'").replace("’", "'").replace("…", "...").replace("—", "---").replace("–", "--").replace("«\u00A0", "\"").replace("\u00A0»", "\"").replace("«", "\"").replace("»", "\"")
        }
        val q = quotePair(lang)
        val (_, start) = Md.frontmatter(text)
        val ls = text.split("\n")
        var fence = false
        val out = ArrayList<String>()
        for ((i, l) in ls.withIndex()) {
            if (i < start) { out.add(l); continue }
            if (isFence(l)) { fence = !fence; out.add(l); continue }
            if (fence) { out.add(l); continue }
            val sb = StringBuilder()
            var p = 0
            for (m in protectedRe.findAll(l)) {
                sb.append(typoSegment(l.substring(p, m.range.first), q)).append(m.value)
                p = m.range.last + 1
            }
            sb.append(typoSegment(l.substring(p), q))
            out.add(sb.toString())
        }
        return out.joinToString("\n")
    }

    private val reHeadLine = Regex("""^#{1,6}\s+\S""")

    /** Curăță nota: spații de la capăt, linii goale multiple, linie goală în jurul titlurilor, marcaje de listă uniforme, numerotare continuă, un singur \n final. */
    fun lint(text: String): String {
        val (_, start) = Md.frontmatter(text)
        val ls = text.split("\n")
        val cleaned = ArrayList<String>()
        var fence = false
        val cnt = HashMap<Int, Int>()
        for (i in 0 until ls.size) {
            var l = ls[i]
            if (i < start) { cleaned.add(l.trimEnd()); continue }
            if (isFence(l)) { fence = !fence; cleaned.add(l.trimEnd()); continue }
            if (fence) { cleaned.add(l); continue }
            val next = if (i + 1 < ls.size) ls[i + 1] else ""
            val hard = l.endsWith("  ") && !l.endsWith("   ") && l.isNotBlank() && next.isNotBlank()
            l = l.trimEnd() + (if (hard) "  " else "")
            val bul = Regex("""^(\s*)[*+](\s+)(?!\*)(.*)$""").matchEntire(l)
            if (bul != null && !Regex("""^(\*\s*){3,}$""").matches(l.trim())) l = bul.groupValues[1] + "-" + bul.groupValues[2] + bul.groupValues[3]
            val hd = Regex("""^(#{1,6}\s+.*?)\s+#+\s*$""").matchEntire(l)
            if (hd != null) l = hd.groupValues[1]
            val num = Regex("""^(\s*)(\d+)([.)])(\s+)(.*)$""").matchEntire(l)
            if (num != null) {
                val ind = num.groupValues[1].length
                for (k in cnt.keys.toList()) if (k > ind) cnt.remove(k)
                val n = if (cnt.containsKey(ind)) cnt[ind]!! + 1 else num.groupValues[2].toInt()
                cnt[ind] = n
                l = num.groupValues[1] + n + num.groupValues[3] + num.groupValues[4] + num.groupValues[5]
            } else if (l.isNotBlank()) {
                val ind = l.takeWhile { it == ' ' || it == '\t' }.length
                for (k in cnt.keys.toList()) if (k >= ind) cnt.remove(k)
            }
            cleaned.add(l)
        }
        val r = ArrayList<String>()
        var inFence = false
        var afterHead = false
        for (i in 0 until cleaned.size) {
            val l = cleaned[i]
            val fenceLine = i >= start && isFence(l)
            val inside = inFence || fenceLine
            if (fenceLine) inFence = !inFence
            val head = i >= start && !inside && reHeadLine.containsMatchIn(l)
            if (afterHead && l.isNotBlank() && r.isNotEmpty() && r.last().isNotBlank()) r.add("")
            afterHead = false
            if (head && r.isNotEmpty() && r.last().isNotBlank()) r.add("")
            if (!inside && l.isBlank() && r.isNotEmpty() && r.last().isBlank()) continue
            r.add(l)
            if (head) afterHead = true
        }
        return r.joinToString("\n").trim('\n') + "\n"
    }
}

/** Fragmente de text cu variabile {{date}}, {{date:+3d:DD.MM.YYYY}}, {{time}}, {{title}}, {{weekday}}, {{selection}}, {{clipboard}}, {{uuid}}, {{cursor}}. */
object Snip {
    private val re = Regex("""\{\{([A-Za-z]+)(?::([^}]*))?}}""")

    private fun dateWith(arg: String?, base: String, time: String, lang: String): String {
        if (arg == null || arg.isEmpty()) return base
        val m = Regex("""^([+-]\d+[dwmy])(?::(.*))?$""").matchEntire(arg)
        if (m != null) {
            val d = DateX.natural(m.groupValues[1], base) ?: base
            val f = m.groupValues[2]
            return if (f.isEmpty()) d else DateX.format(d, f, time, lang)
        }
        return DateX.format(base, arg, time, lang)
    }

    /** Întoarce (textul, poziția lui {{cursor}} sau null). */
    fun expand(tpl: String, title: String, today: String, time: String = "00:00", lang: String = "en", selection: String = "", clipboard: String = "", uuid: String = ""): Pair<String, Int?> {
        var cursor: Int? = null
        val sb = StringBuilder()
        var p = 0
        for (m in re.findAll(tpl)) {
            sb.append(tpl, p, m.range.first)
            p = m.range.last + 1
            val key = m.groupValues[1].lowercase()
            val arg = if (m.groupValues[2].isEmpty()) null else m.groupValues[2]
            when (key) {
                "date" -> sb.append(dateWith(arg, today, time, lang))
                "time" -> sb.append(if (arg == null) time else DateX.format(today, arg, time, lang))
                "yesterday" -> sb.append(DateX.addDays(today, -1))
                "tomorrow" -> sb.append(DateX.addDays(today, 1))
                "title" -> sb.append(title)
                "weekday" -> sb.append(DateX.weekdayName(DateX.weekday(today), lang))
                "selection" -> sb.append(selection)
                "clipboard" -> sb.append(clipboard)
                "uuid" -> sb.append(uuid)
                "cursor" -> cursor = sb.length
                else -> sb.append(m.value)
            }
        }
        sb.append(tpl, p, tpl.length)
        return sb.toString() to cursor
    }
}
