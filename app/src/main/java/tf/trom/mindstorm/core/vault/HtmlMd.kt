package tf.trom.mindstorm.core.vault

/** HTML (sau XHTML din ENEX) → Markdown. Tolerant; ce nu se poate reprezenta se omite, nu se strică. */
object HtmlMd {
    private val SKIP = setOf("script", "style", "head", "title", "noscript", "template", "svg", "iframe", "form", "button", "select", "nav", "footer", "aside")
    private val BLOCK = setOf("p", "div", "section", "article", "header", "main", "h1", "h2", "h3", "h4", "h5", "h6", "ul", "ol", "li", "blockquote", "pre", "table", "hr", "dl", "dt", "dd", "figure", "figcaption", "tr", "en-note", "body", "html", "center", "address", "details", "summary")

    /** Ce se află în `<title>` (sau primul `<h1>`), pentru titlul notei. */
    fun title(html: String): String {
        val r = Markup.parse(html, true)
        val t = r.first("title")?.content()?.trim().orEmpty()
        return (t.ifEmpty { r.first("h1")?.content()?.trim().orEmpty() }).replace(Regex("""\s+"""), " ")
    }

    fun convert(html: String, keepNav: Boolean = false): String {
        val root = Markup.parse(html, true)
        val skip = if (keepNav) SKIP - setOf("nav", "footer", "aside") else SKIP
        val md = blocks(root.kids, skip, 0).joinToString("\n\n")
        return md.replace(Regex("""[ \t]+\n"""), "\n").replace(Regex("""\n{3,}"""), "\n\n").replace(Regex("""(?m)^(- \[[ x]] [^\n]*)\n\n(?=- \[[ x]] )"""), "$1\n").trim() + "\n"
    }

    private fun esc(s: String): String {
        var t = s.replace("\\", "\\\\").replace("*", "\\*").replace("`", "\\`").replace("[", "\\[").replace("]", "\\]")
        t = Regex("""(?<![A-Za-z0-9])_|_(?![A-Za-z0-9])""").replace(t) { "\\_" }
        return t
    }

    private fun isBlock(n: XNode) = !n.isText && n.name in BLOCK

    /** Conținutul unui element ca bloc-uri Markdown separate prin linie goală. */
    private fun blocks(kids: List<XNode>, skip: Set<String>, depth: Int): List<String> {
        val out = ArrayList<String>()
        var run = StringBuilder()
        fun flush() {
            val t = run.toString().replace(Regex("""[ \t]+"""), " ").replace(Regex(""" ?\n ?"""), "\n").trim()
            if (t.isNotEmpty()) out.add(t.replace(Regex("""^#"""), "\\\\#"))
            run = StringBuilder()
        }
        for (k in kids) {
            if (k.isText) { run.append(k.text.replace(Regex("""[\r\n\t ]+"""), " ").let { esc(it) }); continue }
            if (k.name in skip) continue
            if (!isBlock(k)) { run.append(inline(k, skip)); continue }
            flush()
            out.addAll(block(k, skip, depth))
        }
        flush()
        return out
    }

    private fun block(n: XNode, skip: Set<String>, depth: Int): List<String> = when (n.name) {
        "h1", "h2", "h3", "h4", "h5", "h6" -> {
            val t = inlineAll(n.kids, skip).replace(Regex("""\s+"""), " ").trim()
            if (t.isEmpty()) emptyList() else listOf("#".repeat(n.name[1] - '0') + " " + t)
        }
        "ul", "ol" -> listOf(list(n, skip, depth)).filter { it.isNotBlank() }
        "blockquote" -> {
            val inner = blocks(n.kids, skip, depth).joinToString("\n\n")
            if (inner.isBlank()) emptyList() else listOf(inner.split("\n").joinToString("\n") { if (it.isEmpty()) ">" else "> $it" })
        }
        "pre" -> {
            val code = n.first("code")
            val cls = (code?.attr("class") ?: n.attr("class"))
            val lang = Regex("""(?:language|lang)-([A-Za-z0-9+#_-]+)""").find(cls)?.groupValues?.get(1) ?: ""
            val body = rawText(n).trimEnd('\n')
            listOf("```$lang\n$body\n```")
        }
        "hr" -> listOf("---")
        "table" -> table(n, skip)
        "dl" -> blocks(n.kids, skip, depth)
        "dt" -> listOf("**" + inlineAll(n.kids, skip).trim() + "**")
        "dd" -> blocks(n.kids, skip, depth)
        "tr" -> blocks(n.kids, skip, depth)
        "details", "summary", "figure", "figcaption" -> blocks(n.kids, skip, depth)
        "li" -> blocks(n.kids, skip, depth)
        else -> blocks(n.kids, skip, depth)
    }

    private fun rawText(n: XNode): String {
        if (n.isText) return n.text
        if (n.name == "br") return "\n"
        val b = StringBuilder()
        for (k in n.kids) b.append(rawText(k))
        return b.toString()
    }

    private fun list(n: XNode, skip: Set<String>, depth: Int): String {
        val ordered = n.name == "ol"
        var idx = n.attr("start").toIntOrNull() ?: 1
        val lines = ArrayList<String>()
        for (li in n.kids) {
            if (li.isText || li.name != "li") { if (!li.isText && (li.name == "ul" || li.name == "ol")) lines.add(list(li, skip, depth + 1).split("\n").joinToString("\n") { "  $it" }); continue }
            var task = ""
            val box = li.first("input")?.takeIf { it.attr("type") == "checkbox" }
            if (box != null) task = if (box.has("checked")) "[x] " else "[ ] "
            val todo = li.first("en-todo")
            if (todo != null) task = if (todo.attr("checked") == "true") "[x] " else "[ ] "
            val parts = blocks(li.kids.filter { !(it.name == "input" && it.attr("type") == "checkbox") && it.name != "en-todo" }, skip, depth + 1)
            val marker = if (ordered) "${idx++}. " else "- "
            val pad = " ".repeat(marker.length)
            if (parts.isEmpty()) { if (task.isNotEmpty()) lines.add(marker + task.trim()); continue }
            val first = parts[0].split("\n")
            lines.add(marker + task + first[0])
            for (l in first.drop(1)) lines.add(if (l.isEmpty()) "" else pad + l)
            for (p in parts.drop(1)) for (l in p.split("\n")) lines.add(if (l.isEmpty()) "" else pad + l)
        }
        return lines.joinToString("\n")
    }

    private fun cell(n: XNode, skip: Set<String>): String =
        inlineAll(n.kids, skip).replace(Regex("""\s*\n\s*"""), " ").replace("|", "\\|").trim()

    private fun table(n: XNode, skip: Set<String>): List<String> {
        val rows = n.all("tr").map { tr -> tr.kids.filter { it.name == "td" || it.name == "th" }.map { cell(it, skip) } }.filter { it.isNotEmpty() }
        if (rows.isEmpty()) return emptyList()
        val w = rows.maxOf { it.size }
        fun line(r: List<String>) = "| " + (r + List(w - r.size) { "" }).joinToString(" | ") + " |"
        return listOf((listOf(line(rows[0]), "|" + " --- |".repeat(w)) + rows.drop(1).map { line(it) }).joinToString("\n"))
    }

    private fun inlineAll(kids: List<XNode>, skip: Set<String>): String {
        val b = StringBuilder()
        for (k in kids) {
            if (k.isText) b.append(esc(k.text.replace(Regex("""[\r\n\t ]+"""), " ")))
            else if (k.name in skip) continue
            else if (isBlock(k)) { b.append(' ').append(blocks(listOf(k), skip, 0).joinToString(" ")).append(' ') }
            else b.append(inline(k, skip))
        }
        return b.toString().replace(Regex(""" {2,}"""), " ")
    }

    private fun wrap(mark: String, inner: String): String {
        val t = inner.trim()
        if (t.isEmpty()) return inner
        val lead = if (inner.startsWith(" ")) " " else ""
        val tail = if (inner.endsWith(" ")) " " else ""
        return lead + mark + t + mark + tail
    }

    private fun inline(n: XNode, skip: Set<String>): String {
        val inner by lazy { inlineAll(n.kids, skip) }
        return when (n.name) {
            "br" -> "\n"
            "b", "strong" -> wrap("**", inner)
            "i", "em", "cite" -> wrap("*", inner)
            "s", "strike", "del" -> wrap("~~", inner)
            "mark" -> wrap("==", inner)
            "u", "span", "font", "small", "big", "sup", "sub", "abbr", "label", "time", "bdi", "bdo", "q", "kbd", "samp", "var", "ins", "dfn", "data", "wbr" -> inner
            "code", "tt" -> { val t = rawText(n); if (t.isEmpty()) "" else if (t.contains('`')) "`` $t ``" else "`$t`" }
            "a" -> {
                val href = n.attr("href").trim()
                val t = inner.trim()
                if (href.isEmpty() || href.startsWith("#") || href.lowercase().startsWith("javascript:")) inner
                else if (t.isEmpty()) "<$href>" else "[$t](${href.replace(" ", "%20").replace(")", "%29")})"
            }
            "img" -> {
                val src = n.attr("src").trim()
                if (src.isEmpty() || src.startsWith("data:")) "" else "![" + n.attr("alt").replace("[", "").replace("]", "") + "](" + src.replace(" ", "%20") + ")"
            }
            "en-todo" -> if (n.attr("checked") == "true") "- [x] " else "- [ ] "
            "en-media" -> ""
            "input" -> ""
            else -> inner
        }
    }
}
