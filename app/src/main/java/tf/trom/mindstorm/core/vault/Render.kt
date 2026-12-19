package tf.trom.mindstorm.core.vault

import tf.trom.mindstorm.core.vault.Markup.escape as esc

private val IMG_EXT = setOf("png", "jpg", "jpeg", "gif", "webp", "svg", "bmp", "avif")
private fun isImage(t: String) = t.substringAfterLast('.', "").lowercase() in IMG_EXT

private fun slug(s: String): String = s.lowercase().replace(Regex("""[^\p{L}\p{N}\s\-]"""), "").trim().replace(Regex("""\s+"""), "-").ifEmpty { "x" }

/** Notă → HTML/XHTML. Legăturile către note se rezolvă în vault; [href] spune cum arată adresa unei note (altă pagină, capitol EPUB). */
class HtmlOut(
    private val v: Vault? = null,
    private val from: String? = null,
    private val href: (String) -> String? = { Md.baseName(it).replace(' ', '-') + ".html" },
    private val depth: Int = 0,
) {
    private val fns = ArrayList<MB.Fn>()
    private val used = ArrayList<String>()

    fun inl(k: List<MI>): String {
        val b = StringBuilder()
        for (x in k) when (x) {
            is MI.T -> b.append(esc(x.s))
            is MI.Strong -> b.append("<strong>").append(inl(x.k)).append("</strong>")
            is MI.Em -> b.append("<em>").append(inl(x.k)).append("</em>")
            is MI.Del -> b.append("<del>").append(inl(x.k)).append("</del>")
            is MI.Mark -> b.append("<mark>").append(inl(x.k)).append("</mark>")
            is MI.Code -> b.append("<code>").append(esc(x.s)).append("</code>")
            is MI.Link -> b.append("<a href=\"").append(esc(x.url)).append("\">").append(inl(x.k)).append("</a>")
            is MI.Img -> b.append("<img src=\"").append(esc(x.url)).append("\" alt=\"").append(esc(x.alt)).append("\"/>")
            is MI.Tag -> b.append("<span class=\"tag\">#").append(esc(x.s)).append("</span>")
            is MI.Math -> b.append("<span class=\"math\">").append(esc(x.tex)).append("</span>")
            is MI.FnRef -> { if (x.id !in used) used.add(x.id); val n = used.indexOf(x.id) + 1; b.append("<sup><a id=\"fnref-").append(esc(x.id)).append("\" href=\"#fn-").append(esc(x.id)).append("\">").append(n).append("</a></sup>") }
            MI.Br -> b.append("<br/>")
            is MI.Wiki -> b.append(wiki(x))
        }
        return b.toString()
    }

    private fun wiki(x: MI.Wiki): String {
        val label = x.label.ifEmpty { if (x.target.isEmpty()) x.anchor.trimStart('#', '^') else x.target }
        if (x.target.isEmpty()) return "<span class=\"wl\">" + esc(label) + "</span>"
        if (x.embed && isImage(x.target)) return "<img src=\"" + esc(x.target) + "\" alt=\"" + esc(x.label.ifEmpty { x.target }) + "\"/>"
        val p = v?.resolve(x.target, from)
        if (x.embed) {
            if (p == null || v == null || depth >= 2) return "<span class=\"wl missing\">" + esc(label) + "</span>"
            var txt = v.text(p) ?: ""
            if (x.anchor.startsWith("#")) {
                val hs = Md.parse(txt).headings
                val i = hs.indexOfFirst { it.text.trim().equals(x.anchor.substring(1).trim(), true) }
                val r = if (i >= 0) Sections.range(txt, i) else null
                if (r != null) txt = txt.split("\n").subList(r.first, r.second).joinToString("\n")
            }
            return "<div class=\"embed\">" + HtmlOut(v, p, href, depth + 1).blocks(MdDoc.parse(txt)) + "</div>"
        }
        if (p == null && v != null) return "<span class=\"wl missing\">" + esc(label) + "</span>"
        val h = if (p == null) null else href(p)
        return if (h == null) "<span class=\"wl\">" + esc(label) + "</span>" else "<a class=\"wl\" href=\"" + esc(h + (if (x.anchor.startsWith("#")) "#" + slug(x.anchor.substring(1)) else "")) + "\">" + esc(label) + "</a>"
    }

    fun blocks(bs: List<MB>): String {
        val b = StringBuilder()
        for (x in bs) b.append(block(x))
        return b.toString()
    }

    /** Notele de subsol folosite, la sfârșit. */
    fun footnotes(): String {
        if (used.isEmpty()) return ""
        val b = StringBuilder("<hr/><ol class=\"footnotes\">")
        for (id in used) {
            val d = fns.firstOrNull { it.id == id } ?: continue
            b.append("<li id=\"fn-").append(esc(id)).append("\">").append(inl(d.inl)).append(" <a href=\"#fnref-").append(esc(id)).append("\">↩</a></li>")
        }
        return b.append("</ol>").toString()
    }

    fun block(x: MB): String = when (x) {
        is MB.H -> "<h${x.level} id=\"${esc(slug(MdDoc.plain(x.inl)))}\">" + inl(x.inl) + "</h${x.level}>\n"
        is MB.P -> "<p>" + inl(x.inl) + "</p>\n"
        is MB.Code -> "<pre><code" + (if (x.lang.isEmpty()) "" else " class=\"language-${esc(x.lang)}\"") + ">" + esc(x.text) + "</code></pre>\n"
        is MB.Hr -> "<hr/>\n"
        is MB.Math -> "<div class=\"math\">" + esc(x.tex) + "</div>\n"
        is MB.Fn -> { fns.add(x); "" }
        is MB.Q -> if (x.callout == null) "<blockquote>\n" + blocks(x.blocks) + "</blockquote>\n"
            else "<div class=\"callout ${esc(x.callout)}\"><div class=\"callout-title\">" + (if (x.title.isEmpty()) esc(x.callout.replaceFirstChar { it.uppercase() }) else inl(x.title)) + "</div>\n" + blocks(x.blocks) + "</div>\n"
        is MB.Li -> {
            val tag = if (x.ordered) "ol" else "ul"
            val b = StringBuilder("<$tag" + (if (x.ordered && x.start != 1) " start=\"${x.start}\"" else "") + ">\n")
            for (it in x.items) {
                val inner = it.blocks.mapIndexed { i, k -> if (i == 0 && k is MB.P) inl(k.inl) else "\n" + block(k) }.joinToString("")
                if (it.task != null) b.append("<li class=\"task\"><input type=\"checkbox\" disabled=\"disabled\"").append(if (it.task != ' ') " checked=\"checked\"" else "").append("/> ").append(inner).append("</li>\n")
                else b.append("<li>").append(inner).append("</li>\n")
            }
            b.append("</$tag>\n").toString()
        }
        is MB.Tbl -> {
            fun st(i: Int) = when (x.align.getOrElse(i) { 'n' }) { 'c' -> " style=\"text-align:center\""; 'r' -> " style=\"text-align:right\""; 'l' -> " style=\"text-align:left\""; else -> "" }
            val b = StringBuilder("<table>\n<thead><tr>")
            x.head.forEachIndexed { i, c -> b.append("<th${st(i)}>").append(inl(c)).append("</th>") }
            b.append("</tr></thead>\n<tbody>\n")
            for (r in x.rows) { b.append("<tr>"); r.forEachIndexed { i, c -> b.append("<td${st(i)}>").append(inl(c)).append("</td>") }; b.append("</tr>\n") }
            b.append("</tbody></table>\n").toString()
        }
    }
}

object Css {
    const val PAGE = "body{font:16px/1.6 system-ui,sans-serif;max-width:44rem;margin:2rem auto;padding:0 1rem;color:#222}h1,h2,h3{line-height:1.25}a{color:#5e35b1}.wl.missing{color:#b00020}.tag{color:#00796b}" +
        "pre{background:#f4f1fa;padding:.7rem 1rem;overflow:auto;border-radius:6px}code{font-family:ui-monospace,monospace}table{border-collapse:collapse}td,th{border:1px solid #bbb;padding:.3rem .6rem}th{background:#eee}" +
        "blockquote{border-left:4px solid #bbb;margin:1rem 0;padding:.1rem 1rem;color:#444}.callout{border-left:4px solid #5e35b1;background:#f4f1fa;padding:.3rem 1rem;margin:1rem 0}.callout-title{font-weight:700}" +
        ".embed{border-left:3px solid #ccc;padding-left:1rem;margin:1rem 0}li.task{list-style:none;margin-left:-1.2rem}mark{background:#fff3a3}.math{font-family:serif;font-style:italic}" +
        "@media print{body{max-width:none;margin:0}a{color:inherit;text-decoration:none}pre{white-space:pre-wrap}}"
}

object Text {
    fun inl(k: List<MI>): String {
        val b = StringBuilder()
        for (x in k) when (x) {
            is MI.Link -> { val t = MdDoc.plain(x.k); b.append(if (t == x.url || t.isEmpty()) x.url else "$t (${x.url})") }
            is MI.Img -> b.append(x.alt.ifEmpty { x.url })
            is MI.FnRef -> b.append("[").append(x.id).append("]")
            MI.Br -> b.append('\n')
            is MI.Strong -> b.append(inl(x.k)); is MI.Em -> b.append(inl(x.k)); is MI.Del -> b.append(inl(x.k)); is MI.Mark -> b.append(inl(x.k))
            else -> b.append(MdDoc.plain(listOf(x)))
        }
        return b.toString()
    }

    fun blocks(bs: List<MB>, indent: String = ""): String {
        val out = ArrayList<String>()
        for (x in bs) when (x) {
            is MB.H -> { val t = inl(x.inl); out.add(t + "\n" + (if (x.level == 1) "=" else if (x.level == 2) "-" else "·").repeat(maxOf(3, t.length.coerceAtMost(60)))) }
            is MB.P -> out.add(inl(x.inl))
            is MB.Code -> out.add(x.text.split("\n").joinToString("\n") { "    $it" })
            is MB.Hr -> out.add("-----")
            is MB.Math -> out.add(x.tex)
            is MB.Fn -> out.add("[" + x.id + "] " + inl(x.inl))
            is MB.Q -> out.add(((if (x.callout != null) (if (x.title.isEmpty()) x.callout.uppercase() else inl(x.title)) + "\n" else "") + blocks(x.blocks)).split("\n").joinToString("\n") { if (it.isEmpty()) ">" else "> $it" })
            is MB.Li -> out.add(list(x, 0))
            is MB.Tbl -> out.add((listOf(x.head) + x.rows).joinToString("\n") { r -> r.joinToString("\t") { inl(it).replace("\n", " ") } })
        }
        return out.joinToString("\n\n").split("\n").joinToString("\n") { if (it.isEmpty()) it else indent + it }
    }

    private fun list(l: MB.Li, level: Int): String {
        val b = ArrayList<String>()
        var n = l.start
        for (it in l.items) {
            val mark = (if (l.ordered) "${n++}. " else "- ") + (if (it.task != null) (if (it.task != ' ') "[x] " else "[ ] ") else "")
            val pad = "  ".repeat(level)
            var first = true
            for (k in it.blocks) {
                if (k is MB.Li) { b.add(list(k, level + 1)); continue }
                val t = if (k is MB.P) inl(k.inl) else blocks(listOf(k))
                val ls = t.split("\n")
                b.add(pad + (if (first) mark else " ".repeat(mark.length)) + ls[0])
                for (r in ls.drop(1)) b.add(pad + " ".repeat(mark.length) + r)
                first = false
            }
        }
        return b.joinToString("\n")
    }

    fun render(note: String): String = blocks(MdDoc.parse(note)).trim() + "\n"
}

object Latex {
    private fun esc(s: String): String {
        val b = StringBuilder()
        for (c in s) b.append(when (c) {
            '\\' -> "\\textbackslash{}"; '{' -> "\\{"; '}' -> "\\}"; '$' -> "\\$"; '&' -> "\\&"; '#' -> "\\#"; '^' -> "\\^{}"; '_' -> "\\_"; '%' -> "\\%"; '~' -> "\\~{}"
            '\u00A0' -> "~"; else -> c.toString()
        })
        return b.toString()
    }

    fun inl(k: List<MI>, fns: Map<String, List<MI>> = emptyMap()): String {
        val b = StringBuilder()
        for (x in k) when (x) {
            is MI.T -> b.append(esc(x.s))
            is MI.Strong -> b.append("\\textbf{").append(inl(x.k, fns)).append("}")
            is MI.Em -> b.append("\\emph{").append(inl(x.k, fns)).append("}")
            is MI.Del -> b.append("\\sout{").append(inl(x.k, fns)).append("}")
            is MI.Mark -> b.append("\\hl{").append(inl(x.k, fns)).append("}")
            is MI.Code -> b.append("\\texttt{").append(esc(x.s)).append("}")
            is MI.Link -> b.append("\\href{").append(x.url.replace("\\", "").replace("{", "%7B").replace("}", "%7D").replace("%", "\\%").replace("#", "\\#")).append("}{").append(inl(x.k, fns)).append("}")
            is MI.Img -> b.append("[").append(esc(x.alt.ifEmpty { x.url })).append("]")
            is MI.Tag -> b.append("\\#").append(esc(x.s))
            is MI.Math -> b.append("$").append(x.tex).append("$")
            is MI.FnRef -> b.append(fns[x.id]?.let { "\\footnote{" + inl(it, fns) + "}" } ?: "")
            MI.Br -> b.append("\\\\ ")
            is MI.Wiki -> b.append(esc(x.label.ifEmpty { x.target.ifEmpty { x.anchor.trimStart('#', '^') } }))
        }
        return b.toString()
    }

    private val HEADS = listOf("section", "subsection", "subsubsection", "paragraph", "subparagraph")

    fun body(bs: List<MB>, shift: Int, fns: Map<String, List<MI>>): String {
        val b = StringBuilder()
        for (x in bs) when (x) {
            is MB.H -> { val lv = x.level - shift; val t = inl(x.inl, fns); b.append(if (lv in 1..5) "\\${HEADS[lv - 1]}{$t}\n\n" else "\\textbf{$t}\n\n") }
            is MB.P -> b.append(inl(x.inl, fns)).append("\n\n")
            is MB.Code -> b.append("\\begin{verbatim}\n").append(x.text).append("\n\\end{verbatim}\n\n")
            is MB.Hr -> b.append("\\medskip\\hrule\\medskip\n\n")
            is MB.Math -> b.append("\\[\n").append(x.tex).append("\n\\]\n\n")
            is MB.Fn -> {}
            is MB.Q -> b.append("\\begin{quote}\n").append(if (x.callout != null) "\\textbf{" + (if (x.title.isEmpty()) esc(x.callout.replaceFirstChar { it.uppercase() }) else inl(x.title, fns)) + "}\n\n" else "").append(body(x.blocks, shift, fns)).append("\\end{quote}\n\n")
            is MB.Li -> b.append(list(x, shift, fns)).append("\n")
            is MB.Tbl -> {
                val w = maxOf(x.head.size, x.rows.maxOfOrNull { it.size } ?: 0)
                val spec = (0 until w).joinToString("") { when (x.align.getOrElse(it) { 'n' }) { 'c' -> "c"; 'r' -> "r"; else -> "l" } }
                b.append("\\begin{center}\n\\begin{tabular}{|").append(spec.toList().joinToString("|")).append("|}\n\\hline\n")
                fun row(r: List<List<MI>>) = (0 until w).joinToString(" & ") { inl(r.getOrElse(it) { emptyList() }, fns) } + " \\\\ \\hline\n"
                b.append(row(x.head))
                for (r in x.rows) b.append(row(r))
                b.append("\\end{tabular}\n\\end{center}\n\n")
            }
        }
        return b.toString()
    }

    private fun list(l: MB.Li, shift: Int, fns: Map<String, List<MI>>): String {
        val env = if (l.ordered) "enumerate" else "itemize"
        val b = StringBuilder("\\begin{$env}\n")
        for (it in l.items) {
            b.append("\\item ")
            if (it.task != null) b.append(if (it.task != ' ') "$\\boxtimes$ " else "$\\square$ ")
            var first = true
            for (k in it.blocks) {
                if (k is MB.P) { if (!first) b.append("\n\n"); b.append(inl(k.inl, fns)) } else { b.append("\n"); b.append(body(listOf(k), shift, fns).trimEnd()) }
                first = false
            }
            b.append("\n")
        }
        return b.append("\\end{$env}\n").toString()
    }

    /** Un document complet; titlul e primul H1 (dacă e singurul) și restul titlurilor urcă un nivel. */
    fun document(note: String, title: String, lang: String = "en"): String {
        val bs = MdDoc.parse(note)
        val fns = bs.filterIsInstance<MB.Fn>().associate { it.id to it.inl }
        val h1 = bs.filterIsInstance<MB.H>().filter { it.level == 1 }
        val single = h1.size == 1
        val min = bs.filterIsInstance<MB.H>().minOfOrNull { it.level } ?: 1
        val docTitle = if (single) MdDoc.plain(h1[0].inl) else title
        val rest = if (single) bs.filter { it !== h1[0] } else bs
        val shift = if (single) 1 else min - 1
        val head = "\\documentclass[11pt]{article}\n\\usepackage{iftex}\n\\ifPDFTeX\n  \\usepackage[utf8]{inputenc}\n  \\usepackage[T1]{fontenc}\n\\else\n  \\usepackage{fontspec}\n\\fi\n" +
            "\\usepackage[a4paper,margin=2.5cm]{geometry}\n\\usepackage{amssymb}\n\\usepackage[normalem]{ulem}\n\\usepackage{xcolor}\n\\usepackage{soul}\n\\usepackage[hidelinks]{hyperref}\n\\setlength{\\parindent}{0pt}\n\\setlength{\\parskip}{0.6em}\n"
        return head + "\\title{" + esc(docTitle) + "}\n\\date{}\n\\begin{document}\n\\maketitle\n\n" + body(rest, shift, fns).trimEnd() + "\n\n\\end{document}\n"
    }
}

object Opml {
    private class ON(val text: String, var note: String = "") { val kids = ArrayList<ON>() }

    private fun fromList(l: MB.Li): List<ON> = l.items.map { it ->
        val first = it.blocks.firstOrNull()
        val n = ON((if (it.task != null) (if (it.task != ' ') "[x] " else "[ ] ") else "") + (if (first is MB.P) Text.inl(first.inl).replace("\n", " ") else ""))
        for (k in it.blocks.drop(1)) if (k is MB.Li) n.kids.addAll(fromList(k))
        n
    }

    private fun tree(bs: List<MB>): List<ON> {
        val roots = ArrayList<ON>()
        val st = ArrayList<Pair<Int, ON>>()
        fun add(n: ON) { if (st.isEmpty()) roots.add(n) else st[st.size - 1].second.kids.add(n) }
        for (x in bs) when (x) {
            is MB.H -> { val n = ON(Text.inl(x.inl).replace("\n", " ")); while (st.isNotEmpty() && st[st.size - 1].first >= x.level) st.removeAt(st.size - 1); add(n); st.add(x.level to n) }
            is MB.Li -> for (n in fromList(x)) add(n)
            is MB.P -> { val t = Text.inl(x.inl); if (st.isNotEmpty()) { val c = st[st.size - 1].second; c.note = if (c.note.isEmpty()) t else c.note + "\n" + t } else add(ON(t.replace("\n", " "))) }
            is MB.Code -> { val n = ON(x.text.lines().firstOrNull().orEmpty()); n.note = x.text; add(n) }
            is MB.Q, is MB.Tbl, is MB.Math -> { val t = Text.blocks(listOf(x)); add(ON(t.lines().firstOrNull().orEmpty()).also { it.note = t }) }
            else -> {}
        }
        return roots
    }

    private fun attr(s: String) = esc(s).replace("\n", "&#10;")

    private fun emit(n: ON, b: StringBuilder, d: Int) {
        val pad = "  ".repeat(d)
        b.append(pad).append("<outline text=\"").append(attr(n.text)).append("\"")
        if (n.note.isNotEmpty()) b.append(" _note=\"").append(attr(n.note)).append("\"")
        if (n.kids.isEmpty()) b.append("/>\n") else { b.append(">\n"); for (k in n.kids) emit(k, b, d + 1); b.append(pad).append("</outline>\n") }
    }

    /** Una sau mai multe note → OPML; fiecare notă e un nod de sus. */
    fun fromNotes(title: String, notes: List<Pair<String, String>>, wrap: Boolean): String {
        val b = StringBuilder("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<opml version=\"2.0\">\n  <head><title>").append(esc(title)).append("</title></head>\n  <body>\n")
        for ((name, text) in notes) {
            val t = tree(MdDoc.parse(text))
            if (wrap) { val n = ON(name); n.kids.addAll(t); emit(n, b, 2) } else for (n in t) emit(n, b, 2)
        }
        return b.append("  </body>\n</opml>\n").toString()
    }
}
