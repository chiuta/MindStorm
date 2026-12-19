package tf.trom.mindstorm.core.vault

import java.text.Normalizer

data class BibEntry(val type: String, val key: String, val fields: Map<String, String>) {
    fun f(k: String): String = fields[k].orEmpty()
}

data class Person(val last: String, val first: String)

/** Bibliografie: citire BibTeX, note-sursă cu proprietăți, citări `[@cheie]` (sintaxa Pandoc) și stiluri APA, MLA, Chicago, IEEE (aproximative). */
object Bib {
    val styles = listOf("apa", "mla", "chicago", "ieee")

    // ---- BibTeX ----

    fun parse(src: String): List<BibEntry> {
        val out = ArrayList<BibEntry>()
        val macros = HashMap<String, String>()
        var i = 0
        val n = src.length
        fun skipWs() { while (i < n && (src[i].isWhitespace())) i++ }
        fun balanced(open: Char, close: Char): String {
            // i la deschidere; întoarce interiorul și trece de închidere
            var d = 0
            val st = i + 1
            while (i < n) {
                if (src[i] == '\\' && i + 1 < n) { i += 2; continue }
                if (src[i] == open) d++
                if (src[i] == close) { d--; if (d == 0) { val r = src.substring(st, i); i++; return r } }
                i++
            }
            return src.substring(minOf(st, n))
        }
        fun value(): String {
            val sb = StringBuilder()
            while (i < n) {
                skipWs()
                if (i >= n) break
                when {
                    src[i] == '{' -> sb.append(balanced('{', '}'))
                    src[i] == '"' -> {
                        var d = 0
                        val st = ++i
                        while (i < n && !(src[i] == '"' && d == 0)) { if (src[i] == '{') d++; if (src[i] == '}') d--; i++ }
                        sb.append(src.substring(st, minOf(i, n))); i++
                    }
                    else -> {
                        val st = i
                        while (i < n && src[i] != ',' && src[i] != '}' && src[i] != ')' && src[i] != '#' && !src[i].isWhitespace()) i++
                        val tok = src.substring(st, i)
                        sb.append(if (tok.all { it.isDigit() }) tok else macros[tok.lowercase()] ?: tok)
                    }
                }
                skipWs()
                if (i < n && src[i] == '#') i++ else break
            }
            return sb.toString()
        }
        while (i < n) {
            val at = src.indexOf('@', i)
            if (at < 0) break
            i = at + 1
            val ts = i
            while (i < n && (src[i].isLetter())) i++
            val type = src.substring(ts, i).lowercase()
            skipWs()
            if (i >= n || (src[i] != '{' && src[i] != '(')) continue
            val close = if (src[i] == '{') '}' else ')'
            val open = src[i]
            if (type == "comment" || type == "preamble") { balanced(open, close); continue }
            i++
            if (type == "string") {
                skipWs()
                val ks = i
                while (i < n && src[i] != '=' && src[i] != close) i++
                val name = src.substring(ks, i).trim().lowercase()
                if (i < n && src[i] == '=') { i++; macros[name] = value() }
                while (i < n && src[i] != close) i++
                i++
                continue
            }
            skipWs()
            val ks = i
            while (i < n && src[i] != ',' && src[i] != close) i++
            val key = src.substring(ks, i).trim()
            val fields = LinkedHashMap<String, String>()
            while (i < n && src[i] != close) {
                if (src[i] == ',' || src[i].isWhitespace()) { i++; continue }
                val fs = i
                while (i < n && src[i] != '=' && src[i] != ',' && src[i] != close) i++
                val name = src.substring(fs, i).trim().lowercase()
                if (i < n && src[i] == '=') {
                    i++
                    val v = value()
                    if (name.isNotEmpty()) fields[name] = v.trim()
                }
            }
            i++
            if (key.isNotEmpty()) out.add(BibEntry(type, key, fields))
        }
        return out
    }

    private val accents = mapOf('\'' to '\u0301', '`' to '\u0300', '^' to '\u0302', '"' to '\u0308', '~' to '\u0303', 'c' to '\u0327', 'v' to '\u030C',
        'r' to '\u030A', '=' to '\u0304', '.' to '\u0307', 'u' to '\u0306', 'H' to '\u030B')
    private val accentRe = Regex("""\\(['`^"~=.cvruH])\s*(?:\{\s*(\\i|\\j|[A-Za-z])\s*}|(\\i|\\j|[A-Za-z]))""")
    private val specials = listOf("\\ss" to "ß", "\\ae" to "æ", "\\AE" to "Æ", "\\oe" to "œ", "\\OE" to "Œ", "\\aa" to "å", "\\AA" to "Å",
        "\\o" to "ø", "\\O" to "Ø", "\\l" to "ł", "\\L" to "Ł", "\\&" to "&", "\\%" to "%", "\\$" to "$", "\\_" to "_", "\\#" to "#")

    /** Text LaTeX → text simplu: accente, litere speciale, `--`, ghilimele, acolade. */
    fun clean(s: String): String {
        var t = accentRe.replace(s) { m ->
            val b = (m.groupValues[2].ifEmpty { m.groupValues[3] }).removePrefix("\\")
            b + accents[m.groupValues[1][0]]
        }
        for ((a, b) in specials) t = t.replace(Regex(Regex.escape(a) + """(?![A-Za-z])"""), Regex.escapeReplacement(b))
        t = t.replace("---", "—").replace("--", "–").replace("``", "“").replace("''", "”").replace("~", " ")
        t = t.replace(Regex("""\\[A-Za-z]+\*?\s*"""), "").replace("{", "").replace("}", "").replace("\\", "")
        return Normalizer.normalize(t, Normalizer.Form.NFC).replace(Regex("""\s+"""), " ").trim()
    }

    // ---- persoane ----

    private fun splitTop(s: String, sep: (String, Int) -> Int): List<String> {
        val out = ArrayList<String>()
        var d = 0
        var st = 0
        var i = 0
        while (i < s.length) {
            val c = s[i]
            if (c == '{') d++ else if (c == '}') d--
            val len = if (d == 0) sep(s, i) else 0
            if (len > 0) { out.add(s.substring(st, i)); i += len; st = i; continue }
            i++
        }
        out.add(s.substring(st))
        return out
    }

    fun people(s: String): List<Person> =
        splitTop(s) { t, i -> if (t.regionMatches(i, " and ", 0, 5, true)) 5 else 0 }.map { it.trim() }.filter { it.isNotEmpty() }.map { person(it) }

    private fun person(raw: String): Person {
        val parts = splitTop(raw) { t, i -> if (t[i] == ',') 1 else 0 }.map { it.trim() }
        if (parts.size >= 2) return Person(clean(parts[0]), clean(parts.last()))
        val words = splitTop(raw) { t, i -> if (t[i].isWhitespace()) 1 else 0 }.filter { it.isNotBlank() }
        if (words.size == 1) return Person(clean(words[0]), "")
        var k = words.size - 1
        while (k > 1 && words[k - 1].first().isLowerCase()) k--
        return Person(clean(words.subList(k, words.size).joinToString(" ")), clean(words.subList(0, k).joinToString(" ")))
    }

    private fun initials(first: String, dots: Boolean = true): String =
        first.split(Regex("""\s+""")).filter { it.isNotEmpty() }.joinToString(" ") { w ->
            w.split("-").filter { it.isNotEmpty() }.joinToString("-") { p -> p.first().uppercase() + (if (dots) "." else "") }
        }

    private fun names(e: BibEntry, key: String = "author"): List<Person> = people(e.f(key))

    // ---- note-sursă ----

    private val skipProps = setOf("citekey", "entrytype", "tags", "aliases", "cssclasses", "created", "modified")

    /** Sursele din vault: notele cu proprietatea `citekey`. cheie → (cale, intrare). */
    fun sources(v: Vault): Map<String, Pair<String, BibEntry>> {
        val m = LinkedHashMap<String, Pair<String, BibEntry>>()
        for (p in v.paths) {
            val pr = v.info(p)?.props ?: continue
            val key = pr["citekey"]?.toString()?.trim().orEmpty()
            if (key.isEmpty() || m.containsKey(key)) continue
            val f = LinkedHashMap<String, String>()
            for ((k, x) in pr) if (k !in skipProps) f[k.lowercase()] = if (x is List<*>) x.joinToString(if (k == "author" || k == "editor") " and " else ", ") { Fields.show(it) } else Fields.show(x)
            m[key] = p to BibEntry(pr["entrytype"]?.toString()?.lowercase() ?: "misc", key, f)
        }
        return m
    }

    private val noteOrder = listOf("author", "editor", "year", "date", "title", "journal", "booktitle", "publisher", "address", "school", "institution",
        "edition", "volume", "number", "pages", "doi", "isbn", "url", "note")

    /** Textul notei-sursă pentru o intrare BibTeX. */
    fun note(e: BibEntry): String {
        val sb = StringBuilder("---\n")
        sb.append("citekey: ").append(Props.scalar(e.key)).append("\nentrytype: ").append(e.type).append("\n")
        val used = HashSet<String>()
        for (k in noteOrder + e.fields.keys) {
            val v = e.fields[k] ?: continue
            if (!used.add(k) || v.isBlank()) continue
            sb.append(k).append(": ").append(Props.scalar(clean(v))).append("\n")
        }
        sb.append("tags: ").append(Props.list(listOf("source"))).append("\n---\n\n# ").append(clean(e.f("title")).ifEmpty { e.key }).append("\n")
        return sb.toString()
    }

    private fun esc(s: String): String = s.replace("&", "\\&").replace("%", "\\%").replace("#", "\\#").replace("$", "\\$").replace("_", "\\_")

    /** Fișier `.bib` din intrările date. */
    fun toBib(es: List<BibEntry>): String = es.joinToString("\n") { e ->
        "@" + e.type + "{" + e.key + ",\n" + e.fields.entries.filter { it.value.isNotBlank() }.joinToString("") { "  " + it.key + " = {" + esc(it.value) + "},\n" } + "}\n"
    }

    // ---- citări în text ----

    private val keyRe = Regex("""(?<![\p{L}\p{N}_])@([A-Za-z0-9_](?:[A-Za-z0-9_:\-+./]*[A-Za-z0-9_])?)""")
    private val groupRe = Regex("""\[([^\[\]\n]*@[^\[\]\n]*)]""")

    /** Cheile citate în text, în ordinea primei apariții. */
    fun cited(text: String): List<String> = keyRe.findAll(Md.mask(text)).map { it.groupValues[1] }.distinct().toList()

    private fun year(e: BibEntry): String = e.f("year").ifEmpty { e.f("date").take(4) }.ifEmpty { "n.d." }

    /** Citarea în text pentru o intrare: (Autor, an) / (Autor an) / [n]. */
    fun inText(e: BibEntry, style: String, n: Int = 0): String {
        val ps = names(e).ifEmpty { names(e, "editor") }
        val last = ps.map { it.last }
        val who = when (style) {
            "apa" -> when { last.isEmpty() -> clean(e.f("title")); last.size == 1 -> last[0]; last.size == 2 -> last[0] + " & " + last[1]; else -> last[0] + " et al." }
            "mla" -> when { last.isEmpty() -> clean(e.f("title")); last.size == 1 -> last[0]; last.size == 2 -> last[0] + " and " + last[1]; else -> last[0] + " et al." }
            else -> when { last.isEmpty() -> clean(e.f("title")); last.size == 1 -> last[0]; last.size == 2 -> last[0] + " and " + last[1]; last.size == 3 -> last[0] + ", " + last[1] + ", and " + last[2]; else -> last[0] + " et al." }
        }
        return when (style) {
            "apa" -> "($who, ${year(e)})"
            "mla" -> "($who)"
            "ieee" -> "[$n]"
            else -> "($who ${year(e)})"
        }
    }

    private fun pages(s: String): String = clean(s).replace(Regex("""\s*[-–—]+\s*"""), "–")
    private fun doi(e: BibEntry): String = e.f("doi").let { if (it.isEmpty()) e.f("url") else if (it.startsWith("http")) it else "https://doi.org/$it" }
    private fun dot(s: String): String = if (s.isEmpty() || s.last() in ".?!") s else "$s."
    private fun i(s: String): String = if (s.isEmpty()) "" else "*$s*"

    private fun authorList(ps: List<Person>, style: String): String {
        if (ps.isEmpty()) return ""
        fun ap(p: Person) = p.last + (if (p.first.isEmpty()) "" else ", " + initials(p.first))
        fun full(p: Person) = p.last + (if (p.first.isEmpty()) "" else ", " + p.first)
        fun dir(p: Person) = (if (p.first.isEmpty()) "" else p.first + " ") + p.last
        return when (style) {
            "apa" -> when (ps.size) { 1 -> ap(ps[0]); 2 -> ap(ps[0]) + ", & " + ap(ps[1]); else -> ps.dropLast(1).joinToString(", ") { ap(it) } + ", & " + ap(ps.last()) }
            "mla" -> when (ps.size) { 1 -> full(ps[0]); 2 -> full(ps[0]) + ", and " + dir(ps[1]); else -> full(ps[0]) + ", et al" }
            "ieee" -> {
                fun ie(p: Person) = (if (p.first.isEmpty()) "" else initials(p.first) + " ") + p.last
                when { ps.size == 1 -> ie(ps[0]); ps.size == 2 -> ie(ps[0]) + " and " + ie(ps[1]); ps.size > 6 -> ie(ps[0]) + " et al"; else -> ps.dropLast(1).joinToString(", ") { ie(it) } + ", and " + ie(ps.last()) }
            }
            else -> when (ps.size) { 1 -> full(ps[0]); 2 -> full(ps[0]) + ", and " + dir(ps[1]); else -> ps.dropLast(1).mapIndexed { k, p -> if (k == 0) full(p) else dir(p) }.joinToString(", ") + ", and " + dir(ps.last()) }
        }
    }

    /** O intrare de bibliografie, în Markdown (`*…*` = cursiv). [n] = numărul pentru stilul IEEE. */
    fun format(e: BibEntry, style: String, n: Int = 0): String {
        val ps = names(e).ifEmpty { names(e, "editor") }
        val au = authorList(ps, style)
        val title = clean(e.f("title"))
        val y = year(e)
        val container = clean(e.f("journal").ifEmpty { e.f("booktitle") })
        val vol = e.f("volume")
        val no = e.f("number")
        val pp = pages(e.f("pages"))
        val pub = clean(e.f("publisher").ifEmpty { e.f("school").ifEmpty { e.f("institution") } })
        val addr = clean(e.f("address"))
        val link = doi(e)
        val ed = e.f("edition")
        val isArticle = e.type == "article"
        val isBook = e.type == "book" || e.type == "booklet" || e.type == "proceedings" || e.type == "manual"
        val isThesis = e.type.endsWith("thesis")
        val s: String = when (style) {
            "apa" -> {
                val head = if (au.isEmpty()) "" else dot(au) + " "
                val body = when {
                    isArticle -> dot(title) + " " + i(container) + (if (vol.isNotEmpty()) ", *$vol*" else "") + (if (no.isNotEmpty()) "($no)" else "") + (if (pp.isNotEmpty()) ", $pp" else "") + "."
                    isBook -> i(title) + (if (ed.isNotEmpty()) " ($ed ed.)" else "") + ". " + dot(pub)
                    isThesis -> i(title) + " [" + (if (e.type.startsWith("phd")) "Doctoral dissertation" else "Master's thesis") + (if (pub.isNotEmpty()) ", $pub" else "") + "]."
                    else -> dot(title) + (if (container.isNotEmpty()) " In " + i(container) + (if (pp.isNotEmpty()) " (pp. $pp)" else "") + "." else "") + (if (pub.isNotEmpty()) " " + dot(pub) else "")
                }
                head + "($y). " + body + (if (link.isNotEmpty()) " $link" else "")
            }
            "mla" -> {
                val head = if (au.isEmpty()) "" else dot(au) + " "
                val body = when {
                    isArticle -> "\"" + dot(title) + "\" " + i(container) + (if (vol.isNotEmpty()) ", vol. $vol" else "") + (if (no.isNotEmpty()) ", no. $no" else "") + ", $y" + (if (pp.isNotEmpty()) ", pp. $pp" else "") + "."
                    isBook || isThesis -> i(title) + ". " + (if (pub.isNotEmpty()) "$pub, " else "") + y + "."
                    else -> "\"" + dot(title) + "\" " + (if (container.isNotEmpty()) i(container) + ", " else "") + (if (pub.isNotEmpty()) "$pub, " else "") + y + (if (pp.isNotEmpty()) ", pp. $pp" else "") + "."
                }
                head + body + (if (link.isNotEmpty()) " $link." else "")
            }
            "chicago" -> {
                val head = if (au.isEmpty()) "" else dot(au) + " "
                val body = when {
                    isArticle -> "\"" + dot(title) + "\" " + i(container) + (if (vol.isNotEmpty()) " $vol" else "") + (if (no.isNotEmpty()) " ($no)" else "") + (if (pp.isNotEmpty()) ": $pp" else "") + "."
                    isBook || isThesis -> i(title) + ". " + (if (addr.isNotEmpty() && pub.isNotEmpty()) "$addr: $pub." else if (pub.isNotEmpty()) "$pub." else "")
                    else -> "\"" + dot(title) + "\" " + (if (container.isNotEmpty()) "In " + i(container) + (if (pp.isNotEmpty()) ", $pp" else "") + ". " else "") + (if (pub.isNotEmpty()) "$pub." else "")
                }
                head + "$y. " + body + (if (link.isNotEmpty()) " $link." else "")
            }
            else -> {
                val head = if (au.isEmpty()) "" else "$au, "
                val body = when {
                    isArticle -> "\"$title,\" " + i(container) + (if (vol.isNotEmpty()) ", vol. $vol" else "") + (if (no.isNotEmpty()) ", no. $no" else "") + (if (pp.isNotEmpty()) ", pp. $pp" else "") + ", $y."
                    isBook || isThesis -> i(title) + ". " + (if (addr.isNotEmpty() && pub.isNotEmpty()) "$addr: $pub, " else if (pub.isNotEmpty()) "$pub, " else "") + y + "."
                    else -> "\"$title,\" " + (if (container.isNotEmpty()) "in " + i(container) + ", " else "") + (if (pub.isNotEmpty()) "$pub, " else "") + y + (if (pp.isNotEmpty()) ", pp. $pp" else "") + "."
                }
                "[$n] " + head + body + (if (e.f("doi").isNotEmpty()) " doi: " + e.f("doi") + "." else if (link.isNotEmpty()) " [Online]. Available: $link" else "")
            }
        }
        return s.replace(Regex("""\s+"""), " ").replace(" ,", ",").replace("..", ".").trim()
    }

    /** Lista de referințe pentru cheile date (în ordinea dată pentru IEEE, alfabetic după autor și an pentru restul). */
    fun bibliography(entries: List<BibEntry>, style: String): List<String> =
        if (style == "ieee") entries.mapIndexed { k, e -> format(e, style, k + 1) }
        else entries.sortedWith(compareBy({ names(it).firstOrNull()?.last?.lowercase() ?: clean(it.f("title")).lowercase() }, { year(it) }, { it.key })).map { format(it, style) }

    /**
     * Înlocuiește în [text] secțiunea de referințe (titlul [title]) sau o adaugă la sfârșit. Cu [render], citările `[@cheie]` devin
     * citări în text. Întoarce (text nou, chei necunoscute).
     */
    fun apply(v: Vault, text: String, style: String, title: String, render: Boolean): Pair<String, List<String>> {
        val src = sources(v)
        val keys = cited(text)
        val known = keys.filter { src.containsKey(it) }
        val missing = keys.filter { !src.containsKey(it) }
        var t = text
        if (render) {
            val num = known.withIndex().associate { it.value to it.index + 1 }
            fun one(k: String): String? = src[k]?.second?.let { inText(it, style, num[k] ?: 0) }
            t = groupRe.replace(t) { m ->
                val ks = keyRe.findAll(m.groupValues[1]).map { it.groupValues[1] }.toList()
                val ok = ks.mapNotNull { k -> one(k)?.let { k to it } }
                if (ok.isEmpty()) m.value
                else if (style == "ieee") "[" + ok.joinToString(", ") { num[it.first].toString() } + "]"
                else "(" + ok.joinToString("; ") { it.second.removePrefix("(").removeSuffix(")") } + ")"
            }
            t = keyRe.replace(t) { m ->
                val k = m.groupValues[1]
                val e = src[k]?.second ?: return@replace m.value
                val ps = names(e).map { it.last }
                val who = when { ps.isEmpty() -> clean(e.f("title")); ps.size == 1 -> ps[0]; ps.size == 2 -> ps[0] + " and " + ps[1]; else -> ps[0] + " et al." }
                if (style == "ieee") "$who [${num[k]}]" else "$who (${year(e)})"
            }
        }
        val list = bibliography(known.map { src[it]!!.second }, style).joinToString("\n\n")
        if (list.isEmpty()) return t to missing
        val lines = t.trimEnd('\n').split("\n").toMutableList()
        val h = lines.indexOfFirst { it.trim().replace(Regex("""^#+\s+"""), "").equals(title, true) && it.trimStart().startsWith("#") }
        val out = if (h >= 0) {
            val lvl = lines[h].takeWhile { it == '#' }.length
            var e = h + 1
            while (e < lines.size && !(lines[e].startsWith("#") && lines[e].takeWhile { it == '#' }.length <= lvl)) e++
            (lines.subList(0, h + 1) + listOf("") + list.split("\n") + (if (e < lines.size) listOf("") + lines.subList(e, lines.size) else emptyList())).joinToString("\n")
        } else lines.joinToString("\n") + "\n\n## $title\n\n$list"
        return (out.trimEnd('\n') + "\n") to missing
    }

    /** Raportul de verificare: citări fără sursă, surse incomplete, chei și DOI repetate. */
    fun check(v: Vault): Report {
        val src = sources(v)
        val blocks = ArrayList<RB>()
        val keys = HashMap<String, MutableList<String>>()
        val dois = HashMap<String, MutableList<String>>()
        for (p in v.paths) {
            val pr = v.info(p)?.props ?: continue
            pr["citekey"]?.toString()?.trim()?.takeIf { it.isNotEmpty() }?.let { keys.getOrPut(it) { ArrayList() }.add(p) }
            pr["doi"]?.toString()?.trim()?.lowercase()?.takeIf { it.isNotEmpty() && pr.containsKey("citekey") }?.let { dois.getOrPut(it) { ArrayList() }.add(p) }
        }
        val missing = ArrayList<RItem>()
        for (p in v.paths) {
            if (v.info(p)?.props?.containsKey("citekey") == true) continue
            for (k in cited(v.text(p) ?: "")) if (!src.containsKey(k)) missing.add(RItem("@$k", p, Md.baseName(p)))
        }
        val incomplete = ArrayList<RItem>()
        for ((k, pe) in src) {
            val e = pe.second
            val need = ArrayList<String>()
            if (e.f("author").isEmpty() && e.f("editor").isEmpty()) need.add("author")
            if (e.f("title").isEmpty()) need.add("title")
            if (e.f("year").isEmpty() && e.f("date").isEmpty()) need.add("year")
            if (need.isNotEmpty()) incomplete.add(RItem(k, pe.first, need.joinToString(", ")))
        }
        val dupKeys = keys.filter { it.value.size > 1 }.map { (k, ps) -> RItem(k, ps[0], ps.joinToString(", ") { Md.baseName(it) }) }
        val dupDois = dois.filter { it.value.size > 1 }.map { (k, ps) -> RItem(k, ps[0], ps.joinToString(", ") { Md.baseName(it) }) }
        blocks.add(RB.H("@t_bib_sources|${src.size}"))
        blocks.add(RB.H("@t_bib_missing|${missing.size}")); if (missing.isNotEmpty()) blocks.add(RB.L(missing))
        blocks.add(RB.H("@t_bib_incomplete|${incomplete.size}")); if (incomplete.isNotEmpty()) blocks.add(RB.L(incomplete))
        blocks.add(RB.H("@t_bib_dup_keys|${dupKeys.size}")); if (dupKeys.isNotEmpty()) blocks.add(RB.L(dupKeys))
        blocks.add(RB.H("@t_bib_dup_dois|${dupDois.size}")); if (dupDois.isNotEmpty()) blocks.add(RB.L(dupDois))
        return Report("@c_bib_check", blocks)
    }

    /** Raportul cu toate sursele. */
    fun listReport(v: Vault): Report {
        val src = sources(v)
        if (src.isEmpty()) return Report("@c_bib_list", listOf(RB.H("@t_bib_none")))
        val rows = src.values.sortedBy { (names(it.second).firstOrNull()?.last ?: "").lowercase() + year(it.second) }.map { (p, e) ->
            listOf(e.key, names(e).joinToString("; ") { it.last }, year(e), clean(e.f("title")))
        }
        val paths = src.values.sortedBy { (names(it.second).firstOrNull()?.last ?: "").lowercase() + year(it.second) }.map { it.first }
        return Report("@c_bib_list", listOf(RB.T(listOf("@t_col_key", "@t_col_author", "@t_col_year", "@t_col_title"), rows, paths)))
    }
}
