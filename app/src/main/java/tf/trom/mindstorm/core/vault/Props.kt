package tf.trom.mindstorm.core.vault

/** Editarea proprietăților din front matter, păstrând restul textului neatins. */
object Props {
    /** Valoare YAML sigură: text simplu dacă se poate, altfel între ghilimele. */
    fun scalar(s: String): String {
        val v = s.trim()
        val plain = Regex("""^[\p{L}\p{N}_./#\-][\p{L}\p{N}_./# \-]*$""").matches(v) && v.lowercase() !in setOf("true", "false", "null", "yes", "no") && v.toDoubleOrNull() == null
        val date = Regex("""^\d{4}-\d{2}-\d{2}([T ]\d{2}:\d{2}(:\d{2})?)?$""").matches(v)
        return if (v.isEmpty()) "\"\"" else if (plain || date || v.toDoubleOrNull() != null || v == "true" || v == "false") v else "\"" + v.replace("\\", "\\\\").replace("\"", "\\\"") + "\""
    }

    fun list(items: List<String>): String = "[" + items.joinToString(", ") { scalar(it) } + "]"

    private fun range(lines: List<String>): IntRange? {
        if (lines.isEmpty() || lines[0].trim() != "---") return null
        for (i in 1 until lines.size) if (lines[i].trim() == "---" || lines[i].trim() == "...") return 1 until i
        return null
    }

    private fun keyLine(l: String, key: String): Boolean = Regex("""^""" + Regex.escape(key) + """\s*:(\s|$)""").containsMatchIn(l)

    /** Cheia într-un bloc: linia ei plus elementele de listă care o urmează. */
    private fun span(lines: List<String>, r: IntRange, key: String): IntRange? {
        for (i in r) if (keyLine(lines[i], key)) {
            var j = i
            while (j + 1 <= r.last && Regex("""^\s+-\s|^-\s|^\s+\S""").containsMatchIn(lines[j + 1]) && !Regex("""^[^\s#][^:]*:(\s|$)""").containsMatchIn(lines[j + 1])) j++
            return i..j
        }
        return null
    }

    /** Scrie cheia cu valoarea YAML dată; creează front matter-ul dacă lipsește. */
    fun set(text: String, key: String, value: String): String {
        val lines = text.split("\n")
        val r = range(lines)
        if (r == null) return "---\n$key: $value\n---\n" + text
        val sp = span(lines, r, key)
        val out = ArrayList<String>()
        if (sp != null) {
            out.addAll(lines.subList(0, sp.first)); out.add("$key: $value"); out.addAll(lines.subList(sp.last + 1, lines.size))
        } else {
            out.addAll(lines.subList(0, r.last + 1)); out.add("$key: $value"); out.addAll(lines.subList(r.last + 1, lines.size))
        }
        return out.joinToString("\n")
    }

    fun remove(text: String, key: String): String {
        val lines = text.split("\n")
        val r = range(lines) ?: return text
        val sp = span(lines, r, key) ?: return text
        val out = ArrayList<String>()
        out.addAll(lines.subList(0, sp.first)); out.addAll(lines.subList(sp.last + 1, lines.size))
        if (out.size >= 2 && out[0].trim() == "---" && (out[1].trim() == "---" || out[1].trim() == "...")) { out.removeAt(0); out.removeAt(0) }
        return out.joinToString("\n")
    }

    fun rename(text: String, old: String, new: String): String {
        val lines = text.split("\n").toMutableList()
        val r = range(lines) ?: return text
        for (i in r) if (keyLine(lines[i], old)) { lines[i] = new + lines[i].substring(lines[i].indexOf(':')); break }
        return lines.joinToString("\n")
    }

    /** Valorile unei chei de tip listă (etichete, aliasuri), indiferent de forma în care sunt scrise. */
    fun items(text: String, key: String): List<String> {
        val v = Md.frontmatter(text).first[key] ?: return emptyList()
        return if (v is List<*>) v.map { it.toString() } else v.toString().split(",").map { it.trim() }.filter { it.isNotEmpty() }
    }

    fun addItem(text: String, key: String, item: String): String {
        val cur = items(text, key)
        if (cur.any { it.equals(item, true) }) return text
        return set(text, key, list(cur + item))
    }

    fun removeItem(text: String, key: String, item: String): String {
        val cur = items(text, key)
        if (cur.none { it.equals(item, true) }) return text
        val rest = cur.filter { !it.equals(item, true) }
        return if (rest.isEmpty()) remove(text, key) else set(text, key, list(rest))
    }
}

/** Ce se întâmplă automat la salvare, după opțiunile pornite. `old` = textul de dinainte (null pentru o notă nouă). */
object Hooks {
    fun beforeSave(path: String, text: String, old: String?, opts: Options, today: String): String {
        if (!path.endsWith(".md") || path.startsWith(".")) return text
        var t = text
        if (opts.on("lint_save")) t = TextOps.lint(t)
        if (old == null && opts.on("created") && !Md.frontmatter(t).first.containsKey("created")) t = Props.set(t, "created", today)
        if (opts.on("modified") && t.isNotBlank() && (old == null || old != text)) {
            if (Md.frontmatter(t).first["modified"]?.toString() != today) t = Props.set(t, "modified", today)
        }
        return t
    }
}
