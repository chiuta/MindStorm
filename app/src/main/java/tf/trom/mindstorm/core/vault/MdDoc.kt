package tf.trom.mindstorm.core.vault

/** Bloc Markdown (arbore) — baza comună a exporturilor: HTML, prezentare, DOCX, EPUB, LaTeX, text simplu, OPML. */
sealed class MB {
    class H(val level: Int, val inl: List<MI>) : MB()
    class P(val inl: List<MI>) : MB()
    class Li(val items: List<LItem>, val ordered: Boolean, val start: Int = 1) : MB()
    class Q(val blocks: List<MB>, val callout: String? = null, val title: List<MI> = emptyList(), val fold: String = "") : MB()
    class Code(val lang: String, val text: String) : MB()
    class Tbl(val head: List<List<MI>>, val rows: List<List<List<MI>>>, val align: List<Char>) : MB()
    class Math(val tex: String) : MB()
    class Fn(val id: String, val inl: List<MI>) : MB()
    object Hr : MB()
}

/** Element de listă: `task` e caracterul din `[ ]` (sau null), `blocks` conținutul (primul e de obicei un paragraf). */
class LItem(val task: Char?, val blocks: List<MB>)

/** Conținut în linie. */
sealed class MI {
    class T(val s: String) : MI()
    class Strong(val k: List<MI>) : MI()
    class Em(val k: List<MI>) : MI()
    class Del(val k: List<MI>) : MI()
    class Mark(val k: List<MI>) : MI()
    class Code(val s: String) : MI()
    class Link(val k: List<MI>, val url: String) : MI()
    class Wiki(val target: String, val label: String, val embed: Boolean, val anchor: String = "") : MI()
    class Img(val alt: String, val url: String) : MI()
    class Tag(val s: String) : MI()
    class Math(val tex: String) : MI()
    class FnRef(val id: String) : MI()
    object Br : MI()
}

object MdDoc {
    private val reFence = Regex("""^(\s*)(```+|~~~+)\s*([^\s`]*)\s*.*$""")
    private val reHead = Regex("""^\s{0,3}(#{1,6})\s+(.*?)(?:\s+#+)?\s*$""")
    private val reHr = Regex("""^\s{0,3}([-*_])(?:\s*\1){2,}\s*$""")
    private val reList = Regex("""^(\s*)([-*+]|\d{1,9}[.)])\s+(.*)$""")
    private val reTask = Regex("""^\[(.)]\s+(.*)$""")
    private val reDelim = Regex("""^\s*\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?\s*$""")
    private val reCallout = Regex("""^\[!([A-Za-z0-9_-]+)]([+-]?)\s*(.*)$""")
    private val reFnDef = Regex("""^\[\^([^\]\s]+)]:\s*(.*)$""")
    private val reBlockId = Regex("""\s\^[A-Za-z0-9\-]+\s*$""")

    fun parse(text: String): List<MB> {
        val lines = stripComments(Md.body(text).replace("\r\n", "\n").split("\n"))
        return blocks(lines)
    }

    /** `%%…%%` (și pe mai multe linii), în afara blocurilor de cod. */
    fun stripComments(lines: List<String>): List<String> {
        val out = ArrayList<String>()
        var fence = false
        var open = false
        for (l in lines) {
            if (!open && reFence.matches(l)) { fence = !fence; out.add(l); continue }
            if (fence) { out.add(l); continue }
            var s = l
            val b = StringBuilder()
            while (true) {
                if (open) { val e = s.indexOf("%%"); if (e < 0) { s = ""; break }; s = s.substring(e + 2); open = false }
                val st = s.indexOf("%%")
                if (st < 0) { b.append(s); break }
                b.append(s.substring(0, st)); s = s.substring(st + 2); open = true
            }
            val r = b.toString()
            if (r.isBlank() && l.isNotBlank()) continue
            out.add(r)
        }
        return out
    }

    private fun blocks(lines: List<String>): List<MB> {
        val out = ArrayList<MB>()
        var i = 0
        while (i < lines.size) {
            val l = lines[i]
            if (l.isBlank()) { i++; continue }
            val f = reFence.matchEntire(l)
            if (f != null) {
                val ind = f.groupValues[1].length; val mark = f.groupValues[2]; val lang = f.groupValues[3]
                val body = ArrayList<String>(); i++
                while (i < lines.size && !(lines[i].trimStart().startsWith(mark.take(3)) && lines[i].trim().all { it == mark[0] })) { body.add(lines[i].let { if (ind > 0 && it.length >= ind && it.take(ind).isBlank()) it.substring(ind) else it }); i++ }
                i++
                out.add(MB.Code(lang, body.joinToString("\n"))); continue
            }
            if (l.trim().startsWith("$$")) {
                val t = l.trim()
                if (t.length > 3 && t.endsWith("$$")) { out.add(MB.Math(t.removePrefix("$$").removeSuffix("$$").trim())); i++; continue }
                val body = ArrayList<String>(); val first = t.removePrefix("$$"); if (first.isNotBlank()) body.add(first); i++
                while (i < lines.size && !lines[i].trim().endsWith("$$")) { body.add(lines[i]); i++ }
                if (i < lines.size) { val last = lines[i].trim().removeSuffix("$$"); if (last.isNotBlank()) body.add(last); i++ }
                out.add(MB.Math(body.joinToString("\n").trim())); continue
            }
            val h = reHead.matchEntire(l)
            if (h != null) { out.add(MB.H(h.groupValues[1].length, inline(h.groupValues[2].replace(reBlockId, "")))); i++; continue }
            if (reHr.matches(l)) { out.add(MB.Hr); i++; continue }
            if (l.trimStart().startsWith(">")) {
                val inner = ArrayList<String>()
                while (i < lines.size && lines[i].trimStart().startsWith(">")) { inner.add(lines[i].trimStart().removePrefix(">").removePrefix(" ")); i++ }
                val c = reCallout.matchEntire(inner[0].trim())
                if (c != null) out.add(MB.Q(blocks(inner.drop(1)), c.groupValues[1].lowercase(), if (c.groupValues[3].isBlank()) emptyList() else inline(c.groupValues[3]), c.groupValues[2]))
                else out.add(MB.Q(blocks(inner)))
                continue
            }
            val fd = reFnDef.matchEntire(l.trim())
            if (fd != null) { out.add(MB.Fn(fd.groupValues[1], inline(fd.groupValues[2]))); i++; continue }
            if (l.contains('|') && i + 1 < lines.size && reDelim.matches(lines[i + 1]) && lines[i + 1].contains('-')) {
                val head = cells(l); val al = cells(lines[i + 1]).map { c -> val t = c.trim(); if (t.startsWith(":") && t.endsWith(":")) 'c' else if (t.endsWith(":")) 'r' else if (t.startsWith(":")) 'l' else 'n' }
                i += 2
                val rows = ArrayList<List<List<MI>>>()
                while (i < lines.size && lines[i].isNotBlank() && lines[i].contains('|')) { rows.add(cells(lines[i]).map { inline(it) }); i++ }
                out.add(MB.Tbl(head.map { inline(it) }, rows, al)); continue
            }
            val li = reList.matchEntire(l)
            if (li != null) { val (b, ni) = list(lines, i); out.add(b); i = ni; continue }
            // paragraf
            val para = ArrayList<String>()
            while (i < lines.size && lines[i].isNotBlank() && !(para.isNotEmpty() && startsBlock(lines, i))) { para.add(lines[i].trim().replace(reBlockId, "")); i++ }
            out.add(MB.P(inline(para.joinToString("\n"))))
        }
        return out
    }

    private fun startsBlock(lines: List<String>, i: Int): Boolean {
        val l = lines[i]
        return reFence.matches(l) || reHead.matches(l) || reHr.matches(l) || l.trimStart().startsWith(">") || reList.matches(l) || l.trim().startsWith("$$")
    }

    private fun cells(line: String): List<String> {
        var t = line.trim()
        if (t.startsWith("|")) t = t.substring(1)
        if (t.endsWith("|") && !t.endsWith("\\|")) t = t.dropLast(1)
        val out = ArrayList<String>(); val cur = StringBuilder(); var i = 0; var code = false
        while (i < t.length) {
            val c = t[i]
            if (c == '\\' && i + 1 < t.length && t[i + 1] == '|') { cur.append('|'); i += 2; continue }
            if (c == '`') code = !code
            if (c == '|' && !code && !(i > 0 && t.startsWith("]]", i - 2) && t.lastIndexOf("[[", i) > t.lastIndexOf("]]", i - 3))) { out.add(cur.toString().trim()); cur.setLength(0) } else cur.append(c)
            i++
        }
        out.add(cur.toString().trim())
        return out
    }

    private fun indentOf(s: String): Int { var n = 0; for (c in s) { if (c == ' ') n++ else if (c == '\t') n += 4 else break }; return n }

    private fun list(lines: List<String>, from: Int): Pair<MB, Int> {
        val first = reList.matchEntire(lines[from])!!
        val base = indentOf(first.groupValues[1])
        val ordered = first.groupValues[2][0].isDigit()
        val start = if (ordered) first.groupValues[2].takeWhile { it.isDigit() }.toInt() else 1
        val items = ArrayList<LItem>()
        var i = from
        while (i < lines.size) {
            val m = reList.matchEntire(lines[i]) ?: break
            if (indentOf(m.groupValues[1]) != base || m.groupValues[2][0].isDigit() != ordered) break
            val markerW = m.groupValues[1].length + m.groupValues[2].length + 1
            val body = ArrayList<String>(); body.add(m.groupValues[3]); i++
            while (i < lines.size) {
                val n = lines[i]
                if (n.isBlank()) {
                    var j = i; while (j < lines.size && lines[j].isBlank()) j++
                    if (j < lines.size && indentOf(lines[j]) > base) { for (k in i until j) body.add(""); i = j; continue }
                    break
                }
                if (indentOf(n) > base) { body.add(if (n.length >= markerW && n.take(markerW).isBlank()) n.substring(markerW) else n.trimStart()); i++; continue }
                if (reList.matches(n) || startsBlock(lines, i)) break
                body.add(n.trim()); i++
            }
            var task: Char? = null
            var head = body[0].replace(reBlockId, "")
            val t = reTask.matchEntire(head)
            if (t != null) { task = t.groupValues[1][0]; head = t.groupValues[2] }
            body[0] = head
            items.add(LItem(task, blocks(body)))
        }
        return MB.Li(items, ordered, start) to i
    }

    // ---------------- în linie ----------------

    private val reWiki = Regex("""^(!?)\[\[([^\[\]\n]+)]]""")
    private val reImg = Regex("""^!\[([^\]\n]*)]\(([^)\s]+)(?:\s+"[^"]*")?\)""")
    private val reLink = Regex("""^\[([^\]\n]*)]\(([^)\s]+)(?:\s+"[^"]*")?\)""")
    private val reFnRef = Regex("""^\[\^([^\]\s]+)]""")
    private val reTagAt = Regex("""^#([\p{L}\p{N}_\-/]*\p{L}[\p{L}\p{N}_\-/]*)""")
    private val reAuto = Regex("""^<((?:https?|mailto):[^>\s]+)>""")
    private val reUrl = Regex("""^https?://[^\s<>)\]]+""")
    private val reMath = Regex("""^\$([^\s$](?:[^$\n]*[^\s$])?)\$(?![0-9])""")

    fun inline(src: String): List<MI> {
        val out = ArrayList<MI>()
        val buf = StringBuilder()
        fun flush() { if (buf.isNotEmpty()) { out.add(MI.T(buf.toString())); buf.setLength(0) } }
        var i = 0
        val n = src.length
        fun word(c: Char) = c.isLetterOrDigit() || c == '_'
        fun close(mark: String, from: Int): Int {
            var j = from
            while (j < n) {
                val k = src.indexOf(mark, j)
                if (k < 0) return -1
                if (k > from && !src[k - 1].isWhitespace()) return k
                j = k + 1
            }
            return -1
        }
        while (i < n) {
            val c = src[i]
            val rest = src.substring(i)
            if (c == '\\' && i + 1 < n) {
                if (src[i + 1] == '\n') { flush(); out.add(MI.Br); i += 2; continue }
                if (!src[i + 1].isLetterOrDigit() && !src[i + 1].isWhitespace()) { buf.append(src[i + 1]); i += 2; continue }
            }
            if (c == '\n') { flush(); if (out.isNotEmpty() && out.last() === MI.Br) {} else out.add(MI.Br); i++; continue }
            if (c == ' ' && rest.startsWith("  \n")) { flush(); out.add(MI.Br); i += 3; continue }
            if (c == '`') {
                val ticks = rest.takeWhile { it == '`' }.length
                val e = src.indexOf("`".repeat(ticks), i + ticks)
                if (e > 0) { flush(); out.add(MI.Code(src.substring(i + ticks, e).trim())); i = e + ticks; continue }
            }
            if (c == '$') { val m = reMath.find(rest); if (m != null) { flush(); out.add(MI.Math(m.groupValues[1])); i += m.value.length; continue } }
            if (c == '!' || c == '[') {
                val w = reWiki.find(rest)
                if (w != null) {
                    flush()
                    val inner = w.groupValues[2]
                    val label = inner.substringAfter('|', "").trim()
                    val tgt = inner.substringBefore('|')
                    val anchor = if (tgt.contains('#') || tgt.contains('^')) tgt.substring(tgt.indexOfFirst { it == '#' || it == '^' }) else ""
                    val name = tgt.substringBefore('#').substringBefore('^').trim()
                    out.add(MI.Wiki(name, label, w.groupValues[1] == "!", anchor)); i += w.value.length; continue
                }
                val im = reImg.find(rest)
                if (im != null) { flush(); out.add(MI.Img(im.groupValues[1], im.groupValues[2])); i += im.value.length; continue }
                if (c == '[') {
                    val fr = reFnRef.find(rest)
                    if (fr != null) { flush(); out.add(MI.FnRef(fr.groupValues[1])); i += fr.value.length; continue }
                    val lk = reLink.find(rest)
                    if (lk != null) { flush(); out.add(MI.Link(inline(lk.groupValues[1]), lk.groupValues[2])); i += lk.value.length; continue }
                }
            }
            if (c == '<') {
                val a = reAuto.find(rest)
                if (a != null) { flush(); out.add(MI.Link(listOf(MI.T(a.groupValues[1].removePrefix("mailto:"))), a.groupValues[1])); i += a.value.length; continue }
                val br = Regex("""^<br\s*/?>""", RegexOption.IGNORE_CASE).find(rest)
                if (br != null) { flush(); out.add(MI.Br); i += br.value.length; continue }
            }
            if (c == 'h' && (i == 0 || !word(src[i - 1]))) { val u = reUrl.find(rest); if (u != null) { flush(); val t = u.value.trimEnd('.', ',', ';', ':', '!', '?'); out.add(MI.Link(listOf(MI.T(t)), t)); i += t.length; continue } }
            if (c == '*' || c == '_') {
                val dbl = rest.startsWith("$c$c")
                val mark = if (dbl) "$c$c" else "$c"
                val intra = c == '_' && ((i > 0 && word(src[i - 1])))
                if (!intra && i + mark.length < n && !src[i + mark.length].isWhitespace()) {
                    val e = close(mark, i + mark.length)
                    val okClose = e > 0 && !(c == '_' && e + mark.length < n && word(src[e + mark.length]))
                    if (okClose) { flush(); val k = inline(src.substring(i + mark.length, e)); out.add(if (dbl) MI.Strong(k) else MI.Em(k)); i = e + mark.length; continue }
                }
            }
            if ((c == '~' && rest.startsWith("~~")) || (c == '=' && rest.startsWith("=="))) {
                val mark = rest.substring(0, 2)
                if (i + 2 < n && !src[i + 2].isWhitespace()) {
                    val e = close(mark, i + 2)
                    if (e > 0) { flush(); val k = inline(src.substring(i + 2, e)); out.add(if (c == '~') MI.Del(k) else MI.Mark(k)); i = e + 2; continue }
                }
            }
            if (c == '#' && (i == 0 || !(word(src[i - 1]) || src[i - 1] == '/' || src[i - 1] == '&' || src[i - 1] == '#' || src[i - 1] == '\\'))) {
                val t = reTagAt.find(rest)
                if (t != null) { flush(); out.add(MI.Tag(t.groupValues[1].trimEnd('/'))); i += t.value.length; continue }
            }
            buf.append(c); i++
        }
        flush()
        return out
    }

    /** Textul simplu al unui conținut în linie (fără marcaje). */
    fun plain(k: List<MI>): String {
        val b = StringBuilder()
        for (x in k) when (x) {
            is MI.T -> b.append(x.s)
            is MI.Strong -> b.append(plain(x.k))
            is MI.Em -> b.append(plain(x.k))
            is MI.Del -> b.append(plain(x.k))
            is MI.Mark -> b.append(plain(x.k))
            is MI.Code -> b.append(x.s)
            is MI.Link -> b.append(plain(x.k))
            is MI.Wiki -> b.append(x.label.ifEmpty { x.target })
            is MI.Img -> b.append(x.alt)
            is MI.Tag -> b.append("#" + x.s)
            is MI.Math -> b.append(x.tex)
            is MI.FnRef -> {}
            MI.Br -> b.append(' ')
        }
        return b.toString()
    }
}
