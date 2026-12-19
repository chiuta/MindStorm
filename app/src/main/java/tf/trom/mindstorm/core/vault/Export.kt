package tf.trom.mindstorm.core.vault

/** Exporturi care lucrează direct pe text: JSON, Markdown standard, compilarea unui manuscris. */
object Export {
    fun jstr(s: String): String {
        val b = StringBuilder("\"")
        for (c in s) when {
            c == '"' -> b.append("\\\""); c == '\\' -> b.append("\\\\"); c == '\n' -> b.append("\\n"); c == '\r' -> b.append("\\r"); c == '\t' -> b.append("\\t")
            c < ' ' -> b.append("\\u").append(Integer.toHexString(c.code).padStart(4, '0'))
            else -> b.append(c)
        }
        return b.append('"').toString()
    }

    private fun jval(x: Any?): String = when (x) {
        null -> "null"
        is Boolean -> x.toString()
        is Int, is Long -> x.toString()
        is Double -> if (x == Math.floor(x) && Math.abs(x) < 1e15) x.toLong().toString() else x.toString()
        is List<*> -> "[" + x.joinToString(",") { jval(it) } + "]"
        is Map<*, *> -> "{" + x.entries.joinToString(",") { jstr(it.key.toString()) + ":" + jval(it.value) } + "}"
        else -> jstr(x.toString())
    }

    /** Notele alese ca JSON: cale, titlu, etichete, proprietăți, legături, cuvinte și (opțional) textul. */
    fun json(v: Vault, paths: List<String>, withText: Boolean): String {
        val items = paths.map { p ->
            val info = v.info(p) ?: Md.parse(v.text(p) ?: "")
            val text = v.text(p) ?: ""
            val m = LinkedHashMap<String, Any?>()
            m["path"] = p; m["title"] = Md.baseName(p); m["tags"] = info.tags.sorted(); m["properties"] = info.props
            m["links"] = info.links.filter { !it.embed }.map { it.target }.distinct()
            m["tasks"] = info.tasks.size; m["words"] = Md.body(text).split(Regex("""\s+""")).count { it.isNotEmpty() }
            if (withText) m["text"] = text
            jval(m)
        }
        return "[\n" + items.joinToString(",\n") + "\n]\n"
    }

    private fun mapOutside(lines: List<String>, f: (String) -> String): List<String> {
        var fence = false
        return lines.map { l -> if (l.trimStart().startsWith("```") || l.trimStart().startsWith("~~~")) { fence = !fence; l } else if (fence) l else f(l) }
    }

    private fun enc(s: String) = s.replace(" ", "%20")

    /** Markdown pur (CommonMark + GFM): legături obișnuite, callout-uri ca citate, evidențieri ca `<mark>`, fără comentarii și id-uri de bloc. */
    fun standard(text: String, keepProps: Boolean): String {
        val (_, start) = Md.frontmatter(text)
        val src = text.replace("\r\n", "\n").split("\n")
        val head = if (keepProps && start > 0) src.subList(0, start).joinToString("\n") + "\n" else ""
        val body = MdDoc.stripComments(src.drop(start))
        val out = mapOutside(body) { l0 ->
            var l = l0.replace(Regex("""\s\^[A-Za-z0-9\-]+\s*$"""), "")
            l = Regex("""^(\s*>\s*)\[!([A-Za-z0-9_-]+)][+-]?\s*(.*)$""").replace(l) { m ->
                val t = m.groupValues[3].ifBlank { m.groupValues[2].replaceFirstChar { it.uppercase() } }
                m.groupValues[1] + "**" + t + "**"
            }
            l = Regex("""!\[\[([^\]|#^\n]+)(?:[#^][^\]|\n]*)?(?:\|([^\]\n]*))?]]""").replace(l) { m ->
                val t = m.groupValues[1].trim()
                if (t.substringAfterLast('.', "").lowercase() in setOf("png", "jpg", "jpeg", "gif", "webp", "svg", "bmp")) "![" + m.groupValues[2].ifEmpty { t.substringBeforeLast('.') } + "](" + enc(t) + ")"
                else "[" + t + "](" + enc(t) + ".md)"
            }
            l = Fmt.wikiToMd(l)
            Regex("""==([^=\n]+)==""").replace(l) { "<mark>" + it.groupValues[1] + "</mark>" }
        }
        return head + out.joinToString("\n").trimEnd('\n') + "\n"
    }

    private val reHead = Regex("""^(#{1,6})(\s+.*)$""")

    private fun shiftHeads(t: String, d: Int): String = if (d == 0) t else mapOutside(t.split("\n")) { l -> reHead.matchEntire(l)?.let { "#".repeat(minOf(6, maxOf(1, it.groupValues[1].length + d))) + it.groupValues[2] } ?: l }.joinToString("\n")

    /** Notele legate din [index], în ordine, lipite într-un singur text. */
    fun compile(v: Vault, index: String, titles: Boolean, shift: Int, sep: String, today: String): Pair<List<String>, String> {
        val order = ArrayList<String>()
        for (l in Md.parse(v.text(index) ?: "").links) { if (l.embed) continue; val p = v.resolve(l.target, index); if (p != null && p != index && p !in order) order.add(p) }
        val sepText = when (sep) { "rule" -> "\n\n---\n\n"; "pagebreak" -> "\n\n<div style=\"page-break-after: always\"></div>\n\n"; else -> "\n\n" }
        val parts = order.map { p ->
            var t = Md.body(v.text(p) ?: "").trim('\n')
            val first = t.split("\n").firstOrNull { it.isNotBlank() } ?: ""
            if (titles && !first.startsWith("# ")) t = "# " + Md.baseName(p) + "\n\n" + t
            shiftHeads(t, shift).trim('\n')
        }
        val title = Md.titleOf(index, v.text(index) ?: "")
        val text = "---\ncompiled: $today\nsources: ${order.size}\n---\n# $title\n\n" + parts.joinToString(sepText) + "\n"
        return order to text
    }
}
