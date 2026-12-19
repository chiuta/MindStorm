package tf.trom.mindstorm.core.vault

/** Un tabel Markdown: antet + rânduri, aliniere pe coloană ('l', 'r', 'c' sau 'n'), liniile ocupate în text. */
class Tbl(val first: Int, val last: Int, val rows: MutableList<MutableList<String>>, val align: MutableList<Char>)

/** Tabele GFM: detectare, aliniere frumoasă, rânduri/coloane, sortare, CSV. */
object Tables {
    private fun isRow(l: String) = l.contains('|') && l.isNotBlank()

    private fun splitRow(l: String): MutableList<String> {
        var s = l.trim()
        if (s.startsWith("|")) s = s.substring(1)
        if (s.endsWith("|") && !s.endsWith("\\|")) s = s.substring(0, s.length - 1)
        val out = ArrayList<String>()
        val sb = StringBuilder()
        var i = 0
        while (i < s.length) {
            if (s[i] == '\\' && i + 1 < s.length && s[i + 1] == '|') { sb.append("\\|"); i += 2; continue }
            if (s[i] == '|') { out.add(sb.toString().trim()); sb.setLength(0); i++; continue }
            sb.append(s[i]); i++
        }
        out.add(sb.toString().trim())
        return out
    }

    private fun isSep(l: String): Boolean = isRow(l) && splitRow(l).all { Regex("""^:?-+:?$""").matches(it) }

    private fun alignOf(c: String): Char = when {
        c.startsWith(":") && c.endsWith(":") -> 'c'
        c.endsWith(":") -> 'r'
        c.startsWith(":") -> 'l'
        else -> 'n'
    }

    /** Tabelul care conține linia dată (a doua linie trebuie să fie separatorul). */
    fun at(text: String, line: Int): Tbl? {
        val ls = text.split("\n")
        if (line !in ls.indices || !isRow(ls[line])) return null
        var a = line
        while (a > 0 && isRow(ls[a - 1])) a--
        var b = line
        while (b + 1 < ls.size && isRow(ls[b + 1])) b++
        if (b - a < 1 || !isSep(ls[a + 1])) return null
        val head = splitRow(ls[a])
        val n = head.size
        val sep = splitRow(ls[a + 1])
        val align = MutableList(n) { 'n' }
        for (i in 0 until minOf(n, sep.size)) align[i] = alignOf(sep[i])
        val rows = ArrayList<MutableList<String>>()
        rows.add(head)
        for (i in a + 2..b) {
            val r = splitRow(ls[i])
            while (r.size < n) r.add("")
            rows.add(if (r.size > n) r.subList(0, n).toMutableList() else r)
        }
        return Tbl(a, b, rows, align)
    }

    private fun pad(s: String, w: Int, a: Char): String {
        val gap = w - s.length
        if (gap <= 0) return s
        return when (a) { 'r' -> " ".repeat(gap) + s; 'c' -> " ".repeat(gap / 2) + s + " ".repeat(gap - gap / 2); else -> s + " ".repeat(gap) }
    }

    fun render(t: Tbl): List<String> {
        val n = t.align.size
        val w = IntArray(n) { c -> maxOf(3, t.rows.maxOf { it[c].length }) }
        fun line(r: List<String>) = "| " + (0 until n).joinToString(" | ") { pad(r[it], w[it], t.align[it]) } + " |"
        val sep = "| " + (0 until n).joinToString(" | ") { c ->
            val dashes = w[c]
            when (t.align[c]) { 'l' -> ":" + "-".repeat(dashes - 1); 'r' -> "-".repeat(dashes - 1) + ":"; 'c' -> ":" + "-".repeat(dashes - 2) + ":"; else -> "-".repeat(dashes) }
        } + " |"
        val out = ArrayList<String>()
        out.add(line(t.rows[0])); out.add(sep)
        for (i in 1 until t.rows.size) out.add(line(t.rows[i]))
        return out
    }

    private fun lineOf(text: String, pos: Int): Int = text.substring(0, pos.coerceIn(0, text.length)).count { it == '\n' }

    /** Coloana în care se află cursorul (numărând barele | neprotejate înaintea lui). */
    fun colAt(text: String, pos: Int): Int {
        val ls = Fmt.lineStart(text, pos)
        val before = text.substring(ls, pos.coerceIn(ls, text.length))
        var n = 0
        var i = 0
        while (i < before.length) { if (before[i] == '\\') { i += 2; continue }; if (before[i] == '|') n++; i++ }
        val lead = if (text.substring(ls).trimStart().startsWith("|")) 1 else 0
        return maxOf(0, n - lead)
    }

    private fun replaceTable(text: String, t: Tbl, cursorRow: Int): Ed {
        val ls = text.split("\n")
        val lines = render(t)
        val before = ls.subList(0, t.first)
        val after = ls.subList(t.last + 1, ls.size)
        val all = ArrayList<String>(before)
        all.addAll(lines)
        all.addAll(after)
        val nt = all.joinToString("\n")
        val rowLine = t.first + (if (cursorRow == 0) 0 else cursorRow + 1)
        val pos = all.take(rowLine).sumOf { it.length + 1 } + all[rowLine.coerceIn(0, all.size - 1)].length
        return Ed(nt, pos, pos)
    }

    private fun rowIndex(t: Tbl, text: String, pos: Int): Int {
        val ln = lineOf(text, pos)
        val k = ln - t.first
        return when { k <= 0 -> 0; k == 1 -> 0; else -> k - 1 }
    }

    fun format(text: String, pos: Int): Ed? {
        val t = at(text, lineOf(text, pos)) ?: return null
        return replaceTable(text, t, rowIndex(t, text, pos))
    }

    fun addRow(text: String, pos: Int, below: Boolean = true): Ed? {
        val t = at(text, lineOf(text, pos)) ?: return null
        val r = rowIndex(t, text, pos)
        val blank = MutableList(t.align.size) { "" }
        val idx = if (r == 0 && lineOf(text, pos) - t.first <= 1) 1 else (if (below) r + 1 else r)
        t.rows.add(idx.coerceIn(1, t.rows.size), blank)
        return replaceTable(text, t, idx.coerceIn(1, t.rows.size - 1))
    }

    fun delRow(text: String, pos: Int): Ed? {
        val t = at(text, lineOf(text, pos)) ?: return null
        val r = rowIndex(t, text, pos)
        if (r == 0 || t.rows.size <= 2) return null
        t.rows.removeAt(r)
        return replaceTable(text, t, minOf(r, t.rows.size - 1))
    }

    fun moveRow(text: String, pos: Int, dir: Int): Ed? {
        val t = at(text, lineOf(text, pos)) ?: return null
        val r = rowIndex(t, text, pos)
        val to = r + dir
        if (r == 0 || to < 1 || to >= t.rows.size) return null
        val row = t.rows.removeAt(r)
        t.rows.add(to, row)
        return replaceTable(text, t, to)
    }

    fun addCol(text: String, pos: Int, right: Boolean = true): Ed? {
        val t = at(text, lineOf(text, pos)) ?: return null
        val c = colAt(text, pos).coerceIn(0, t.align.size - 1)
        val at0 = if (right) c + 1 else c
        for (r in t.rows) r.add(at0, "")
        t.align.add(at0, 'n')
        return replaceTable(text, t, rowIndex(t, text, pos))
    }

    fun delCol(text: String, pos: Int): Ed? {
        val t = at(text, lineOf(text, pos)) ?: return null
        if (t.align.size <= 1) return null
        val c = colAt(text, pos).coerceIn(0, t.align.size - 1)
        for (r in t.rows) r.removeAt(c)
        t.align.removeAt(c)
        return replaceTable(text, t, rowIndex(t, text, pos))
    }

    fun setAlign(text: String, pos: Int, a: Char): Ed? {
        val t = at(text, lineOf(text, pos)) ?: return null
        t.align[colAt(text, pos).coerceIn(0, t.align.size - 1)] = a
        return replaceTable(text, t, rowIndex(t, text, pos))
    }

    /** Sortează rândurile (fără antet) după coloana col (de la 0); numerele se compară ca numere. */
    fun sort(text: String, pos: Int, col: Int, desc: Boolean): Ed? {
        val t = at(text, lineOf(text, pos)) ?: return null
        val c = col.coerceIn(0, t.align.size - 1)
        val body = t.rows.subList(1, t.rows.size).toMutableList()
        val numeric = body.all { it[c].replace(",", ".").toDoubleOrNull() != null || it[c].isEmpty() }
        val cmp = Comparator<MutableList<String>> { x, y ->
            if (numeric) (x[c].replace(",", ".").toDoubleOrNull() ?: 0.0).compareTo(y[c].replace(",", ".").toDoubleOrNull() ?: 0.0) else TextOps.natCmp(x[c], y[c])
        }
        val sorted = body.sortedWith(cmp).let { if (desc) it.reversed() else it }
        while (t.rows.size > 1) t.rows.removeAt(1)
        t.rows.addAll(sorted)
        return replaceTable(text, t, 0)
    }

    fun empty(rows: Int, cols: Int): String {
        val c = cols.coerceIn(1, 20)
        val t = Tbl(0, 0, ArrayList(), MutableList(c) { 'n' })
        t.rows.add(MutableList(c) { "" })
        for (i in 0 until rows.coerceIn(1, 100)) t.rows.add(MutableList(c) { "" })
        return render(t).joinToString("\n") + "\n"
    }

    private fun csvSplit(line: String, d: Char): MutableList<String> {
        val out = ArrayList<String>()
        val sb = StringBuilder()
        var q = false
        var i = 0
        while (i < line.length) {
            val ch = line[i]
            if (q) {
                if (ch == '"' && i + 1 < line.length && line[i + 1] == '"') { sb.append('"'); i += 2; continue }
                if (ch == '"') { q = false; i++; continue }
                sb.append(ch)
            } else if (ch == '"') q = true
            else if (ch == d) { out.add(sb.toString().trim()); sb.setLength(0) }
            else sb.append(ch)
            i++
        }
        out.add(sb.toString().trim())
        return out
    }

    /** CSV/TSV (delimitatorul se ghicește: tab, ; sau ,) → tabel Markdown. */
    fun fromCsv(csv: String): String? {
        val ls = csv.split("\n").map { it.trimEnd('\r') }.filter { it.isNotBlank() }
        if (ls.isEmpty()) return null
        val d = listOf('\t', ';', ',').maxByOrNull { c -> ls[0].count { it == c } } ?: ','
        if (ls[0].count { it == d } == 0) return null
        val rows = ls.map { csvSplit(it, d) }
        val n = rows.maxOf { it.size }
        val t = Tbl(0, 0, ArrayList(), MutableList(n) { 'n' })
        for (r in rows) { while (r.size < n) r.add(""); t.rows.add(r.map { it.replace("|", "\\|") }.toMutableList()) }
        if (t.rows.size == 1) t.rows.add(MutableList(n) { "" })
        return render(t).joinToString("\n") + "\n"
    }

    fun toCsv(text: String, pos: Int): String? {
        val t = at(text, lineOf(text, pos)) ?: return null
        fun q(s: String): String { val v = s.replace("\\|", "|"); return if (v.contains(',') || v.contains('"') || v.contains('\n')) "\"" + v.replace("\"", "\"\"") + "\"" else v }
        return t.rows.joinToString("\n") { r -> r.joinToString(",") { q(it) } } + "\n"
    }

    fun transpose(text: String, pos: Int): Ed? {
        val t = at(text, lineOf(text, pos)) ?: return null
        val n = t.align.size
        val m = t.rows.size
        val rows = ArrayList<MutableList<String>>()
        for (c in 0 until n) rows.add(MutableList(m) { r -> t.rows[r][c] })
        val nt = Tbl(t.first, t.last, rows, MutableList(m) { 'n' })
        return replaceTable(text, nt, 0)
    }

    private val number = Regex("""^[-+]?\d+(?:[.,]\d+)?$""")

    /** Numărul dintr-o celulă („1 250,5 lei" nu e număr; „12%" și „ 3,5 " sunt). */
    private fun num(cell: String): Double? {
        val s = cell.trim().removeSuffix("%").trim().replace('\u00A0', ' ').replace(" ", "")
        return if (number.matches(s)) s.replace(',', '.').toDoubleOrNull() else null
    }

    /** Adaugă (sau înlocuiește) rândul de totaluri: suma, media, minimul, maximul sau numărul de celule pline din fiecare coloană. */
    fun total(text: String, pos: Int, op: String): Ed? {
        val t = at(text, lineOf(text, pos)) ?: return null
        if (t.rows.size < 2) return null
        val sym = when (op) { "avg" -> "μ"; "min" -> "min"; "max" -> "max"; "count" -> "n"; else -> "Σ" }
        if (t.rows.size > 2 && t.rows.last().firstOrNull()?.trim() == sym) t.rows.removeAt(t.rows.size - 1)
        val body = t.rows.drop(1)
        val row = MutableList(t.align.size) { "" }
        row[0] = sym
        for (c in 1 until row.size) {
            if (op == "count") { row[c] = body.count { it.getOrElse(c) { "" }.isNotBlank() }.toString(); continue }
            val xs = body.mapNotNull { num(it.getOrElse(c) { "" }) }
            if (xs.isEmpty()) continue
            val v = when (op) { "avg" -> xs.average(); "min" -> xs.min(); "max" -> xs.max(); else -> xs.sum() }
            row[c] = Fields.show(Math.round(v * 1_000_000.0) / 1_000_000.0)
        }
        t.rows.add(row)
        return replaceTable(text, t, t.rows.size - 1)
    }
}
