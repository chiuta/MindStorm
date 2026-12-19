package tf.trom.mindstorm.core.vault

/** Un nod XML/HTML: element (`name` nevid) sau text (`name` gol, conținutul în `text`). */
class XNode(val name: String, val attrs: Map<String, String> = emptyMap(), val text: String = "") {
    val kids = ArrayList<XNode>()
    val isText: Boolean get() = name.isEmpty()
    fun attr(k: String): String = attrs[k] ?: ""
    fun has(k: String): Boolean = attrs.containsKey(k)

    /** Toți descendenții cu numele dat, în ordinea documentului. */
    fun all(n: String): List<XNode> {
        val out = ArrayList<XNode>()
        fun walk(x: XNode) { for (k in x.kids) { if (k.name == n) out.add(k); walk(k) } }
        walk(this)
        return out
    }
    fun first(n: String): XNode? = all(n).firstOrNull()
    fun child(n: String): XNode? = kids.firstOrNull { it.name == n }
    fun children(n: String): List<XNode> = kids.filter { it.name == n }

    /** Tot textul din interior, concatenat. */
    fun content(): String {
        if (isText) return text
        val b = StringBuilder()
        for (k in kids) b.append(k.content())
        return b.toString()
    }
}

/** Parser tolerant pentru XML (ENEX, OPML) și HTML (pagini, favorite). Fără dependențe de platformă. */
object Markup {
    private val VOID = setOf("br", "hr", "img", "input", "meta", "link", "source", "wbr", "area", "base", "col", "embed", "param", "track", "en-todo", "en-media")
    private val NAMED = mapOf(
        "amp" to "&", "lt" to "<", "gt" to ">", "quot" to "\"", "apos" to "'", "nbsp" to "\u00A0", "copy" to "©", "reg" to "®", "hellip" to "…",
        "mdash" to "—", "ndash" to "–", "lsquo" to "‘", "rsquo" to "’", "ldquo" to "“", "rdquo" to "”", "laquo" to "«", "raquo" to "»",
        "euro" to "€", "deg" to "°", "middot" to "·", "bull" to "•", "trade" to "™", "times" to "×", "para" to "¶", "sect" to "§",
    )

    fun unescape(s: String): String {
        if (!s.contains('&')) return s
        return Regex("""&(#[xX][0-9a-fA-F]+|#\d+|[A-Za-z][A-Za-z0-9]*);""").replace(s) { m ->
            val g = m.groupValues[1]
            when {
                g.startsWith("#x") || g.startsWith("#X") -> g.substring(2).toIntOrNull(16)?.let { cp(it) } ?: m.value
                g.startsWith("#") -> g.substring(1).toIntOrNull()?.let { cp(it) } ?: m.value
                else -> NAMED[g] ?: m.value
            }
        }
    }

    private fun cp(n: Int): String = if (n in 1..0x10FFFF && n !in 0xD800..0xDFFF) String(Character.toChars(n)) else ""

    fun escape(s: String): String = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;")

    private fun attrs(src: String, html: Boolean): Map<String, String> {
        val out = LinkedHashMap<String, String>()
        val re = Regex("""([^\s=/>"']+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+)))?""")
        for (m in re.findAll(src)) {
            val k = if (html) m.groupValues[1].lowercase() else m.groupValues[1]
            val v = m.groups[2]?.value ?: m.groups[3]?.value ?: m.groups[4]?.value ?: ""
            out[k] = unescape(v)
        }
        return out
    }

    fun parse(src: String, html: Boolean): XNode {
        val root = XNode("#root")
        val stack = ArrayList<XNode>().also { it.add(root) }
        fun top() = stack[stack.size - 1]
        fun addText(t: String) { if (t.isNotEmpty()) top().kids.add(XNode("", text = t)) }
        fun closeTo(n: String, stopAt: Set<String>): Boolean {
            var i = stack.size - 1
            while (i > 0 && stack[i].name != n) { if (stack[i].name in stopAt) return false; i-- }
            if (i <= 0) return false
            while (stack.size > i) stack.removeAt(stack.size - 1)
            return true
        }
        var i = 0
        val n = src.length
        while (i < n) {
            val lt = src.indexOf('<', i)
            if (lt < 0) { addText(unescape(src.substring(i))); break }
            if (lt > i) addText(unescape(src.substring(i, lt)))
            i = lt
            when {
                src.startsWith("<!--", i) -> { val e = src.indexOf("-->", i + 4); i = if (e < 0) n else e + 3 }
                src.startsWith("<![CDATA[", i) -> { val e = src.indexOf("]]>", i + 9); addText(src.substring(i + 9, if (e < 0) n else e)); i = if (e < 0) n else e + 3 }
                src.startsWith("<!", i) || src.startsWith("<?", i) -> { val e = src.indexOf('>', i); i = if (e < 0) n else e + 1 }
                src.startsWith("</", i) -> {
                    val e = src.indexOf('>', i); val raw = src.substring(i + 2, if (e < 0) n else e).trim()
                    val nm = if (html) raw.lowercase() else raw
                    closeTo(nm, emptySet())
                    i = if (e < 0) n else e + 1
                }
                else -> {
                    val m = Regex("""^<([A-Za-z_][^\s/>]*)((?:"[^"]*"|'[^']*'|[^>"'])*)>""").find(src.substring(i, minOf(n, i + 4000)))
                    if (m == null) { addText("<"); i++; continue }
                    val nm = if (html) m.groupValues[1].lowercase() else m.groupValues[1]
                    var rest = m.groupValues[2]
                    val selfClose = rest.trimEnd().endsWith("/")
                    if (selfClose) rest = rest.trimEnd().removeSuffix("/")
                    i += m.value.length
                    if (html) autoClose(nm, stack)
                    val el = XNode(nm, attrs(rest, html))
                    top().kids.add(el)
                    if (html && (nm == "script" || nm == "style")) {
                        val e = src.indexOf("</$nm", i, ignoreCase = true)
                        val end = if (e < 0) n else e
                        if (end > i) el.kids.add(XNode("", text = src.substring(i, end)))
                        val g = src.indexOf('>', end); i = if (g < 0) n else g + 1
                        continue
                    }
                    if (!selfClose && !(html && nm in VOID)) stack.add(el)
                }
            }
        }
        return root
    }

    private fun autoClose(nm: String, stack: ArrayList<XNode>) {
        fun popTo(i: Int) { while (stack.size > i) stack.removeAt(stack.size - 1) }
        val stops = setOf("ul", "ol", "table", "dl", "body", "blockquote")
        fun nearest(names: Set<String>, stop: Set<String>): Int {
            var i = stack.size - 1
            while (i > 0) { if (stack[i].name in names) return i; if (stack[i].name in stop) return -1; i-- }
            return -1
        }
        when (nm) {
            "li" -> nearest(setOf("li"), stops).let { if (it > 0) popTo(it) }
            "dt", "dd" -> nearest(setOf("dt", "dd"), stops).let { if (it > 0) popTo(it) }
            "p" -> if (stack.size > 1 && stack[stack.size - 1].name == "p") popTo(stack.size - 1)
            "tr" -> nearest(setOf("tr"), setOf("table")).let { if (it > 0) popTo(it) }
            "td", "th" -> nearest(setOf("td", "th"), setOf("tr", "table")).let { if (it > 0) popTo(it) }
        }
    }
}
