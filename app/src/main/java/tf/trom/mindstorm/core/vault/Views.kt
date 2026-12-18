package tf.trom.mindstorm.core.vault

/** O coloană de vedere: un câmp (`name`) sau o formulă (`node`), cu eticheta ei. */
class VCol(val label: String, val name: String?, val node: FNode?)

/**
 * Vederi peste note: tabel, listă, tablă, calendar, galerie, cronologie, grafic, tabel pivot.
 * Alegerile vederii sunt un dicționar de text (aceleași chei ca parametrii comenzilor și ca o vedere salvată):
 * `scope`, `filter`, `cols`, `sort`, `group`, `limit`, `summary`, `order`, `date`, `end`, `month`, `value`, `op`, `kind`, `rows`, `columns`.
 * O coloană e un câmp (`status`, `file.name`) sau o formulă: `Zile = dateBetween(due, today())`.
 */
object Views {
    val types = listOf("table", "list", "board", "calendar", "gallery", "timeline", "chart", "pivot", "query")
    val opChoices = listOf("count", "sum", "avg", "min", "max", "median", "unique", "filled")
    private val numericOps = setOf("sum", "avg", "min", "max", "median", "range")
    private val dateOps = setOf("earliest", "latest")
    private val labelEq = Regex("""^([^=<>!(){}\[\]"']+?)\s*=(?!=)\s*(.+)$""")

    // ------------------------------------------------------------------ texte

    /** Text de la utilizator pus într-un raport: un „@” la început nu trebuie luat drept cheie de traducere. */
    fun raw(s: String): String = if (s.startsWith("@")) "\u200B$s" else s

    /** Argument într-un text `@cheie|arg`: fără „|”, fără „@” la început. */
    fun arg(s: String): String = raw(s.replace("|", "¦").replace("\n", " "))

    fun enc(m: Map<String, String>): String = m.entries.joinToString("\u001e") { it.key + "\u001f" + it.value }

    fun dec(s: String): Map<String, String> {
        val m = LinkedHashMap<String, String>()
        if (s.isEmpty()) return m
        for (p in s.split("\u001e")) { val i = p.indexOf('\u001f'); if (i > 0) m[p.substring(0, i)] = p.substring(i + 1) }
        return m
    }

    private fun a(m: Map<String, String>, k: String): String = (m[k] ?: "").trim()
    private fun n(m: Map<String, String>, k: String, d: Int): Int = a(m, k).toIntOrNull() ?: d

    // ------------------------------------------------------------------ coloane

    fun splitTop(s: String): List<String> {
        val out = ArrayList<String>()
        val cur = StringBuilder()
        var depth = 0
        var q = ' '
        for (c in s) {
            when {
                q != ' ' -> { cur.append(c); if (c == q) q = ' ' }
                c == '"' || c == '\'' -> { q = c; cur.append(c) }
                c == '(' || c == '[' || c == '{' -> { depth++; cur.append(c) }
                c == ')' || c == ']' || c == '}' -> { depth--; cur.append(c) }
                c == ',' && depth <= 0 -> { out.add(cur.toString().trim()); cur.clear() }
                else -> cur.append(c)
            }
        }
        out.add(cur.toString().trim())
        return out.filter { it.isNotEmpty() }
    }

    fun parseCol(item: String): VCol {
        val t = item.trim()
        if (t.startsWith("=")) { val e = t.substring(1).trim(); return VCol(e, null, Formula.parse(e)) }
        val m = labelEq.matchEntire(t)
        if (m != null) return VCol(m.groupValues[1].trim(), null, Formula.parse(m.groupValues[2].trim()))
        return VCol(t, t, null)
    }

    fun cols(m: Map<String, String>): List<VCol> = splitTop(a(m, "cols")).map { parseCol(it) }

    fun cell(c: VCol, p: String, env: Env): Any? {
        env.path = p
        return try {
            if (c.node != null) Formula.eval(c.node, env) else env.get(p, c.name ?: "")
        } catch (e: Exception) { "#ERR" }
    }

    private fun isName(c: VCol): Boolean = c.name != null && c.name.lowercase() == "file.name"

    /** Coloanele afișate: numele notei mereu prima (dacă nu e cerută explicit), apoi cele alese. */
    fun shown(cols: List<VCol>): List<VCol> = if (cols.any { isName(it) }) cols else listOf(VCol("@t_col_note", "file.name", null)) + cols

    // ------------------------------------------------------------------ alegerea notelor

    class SortKey(val col: VCol, val desc: Boolean)

    fun sortKeys(s: String, cols: List<VCol>): List<SortKey> = splitTop(s).map { raw0 ->
        var t = raw0.trim()
        var desc = false
        if (t.startsWith("-")) { desc = true; t = t.substring(1).trim() }
        val low = t.lowercase()
        if (low.endsWith(" desc")) { desc = true; t = t.substring(0, t.length - 5).trim() } else if (low.endsWith(" asc")) t = t.substring(0, t.length - 4).trim()
        val known = cols.firstOrNull { it.label.equals(t, true) }
        SortKey(known ?: parseCol(t), desc)
    }

    private fun cmpKey(x: Any?, y: Any?, desc: Boolean): Int {
        val ex = x == null || (x is String && x.isEmpty()); val ey = y == null || (y is String && y.isEmpty())
        if (ex && ey) return 0
        if (ex) return 1
        if (ey) return -1
        val d = Formula.compare(x, y)
        return if (desc) -d else d
    }

    /** Notele vederii: domeniul, filtrul (formulă), ordinea și limita. */
    fun select(v: Vault, m: Map<String, String>, env: Env, cols: List<VCol>): List<String> {
        var paths = Query.scope(v, a(m, "scope"))
        val f = a(m, "filter")
        if (f.isNotEmpty()) {
            val node = Formula.parse(f)
            paths = paths.filter { p -> env.path = p; try { Formula.truthy(Formula.eval(node, env)) } catch (e: Exception) { false } }
        }
        val keys = sortKeys(a(m, "sort"), cols)
        if (keys.isNotEmpty()) {
            val vals = HashMap<String, List<Any?>>()
            for (p in paths) vals[p] = keys.map { cell(it.col, p, env) }
            val idx = HashMap<String, Int>()
            paths.forEachIndexed { i, p -> idx[p] = i }
            paths = paths.sortedWith { p, q ->
                var d = 0
                for ((i, k) in keys.withIndex()) { d = cmpKey(vals[p]!![i], vals[q]!![i], k.desc); if (d != 0) break }
                if (d != 0) d else idx[p]!!.compareTo(idx[q]!!)
            }
        }
        val lim = n(m, "limit", 0)
        return if (lim > 0) paths.take(lim) else paths
    }

    /** Cheile de grupare ale unei valori: o listă pune nota în fiecare grup; golul e grupul „”. */
    fun groupKeys(x: Any?): List<String> {
        if (x is List<*>) {
            val ks = x.map { Fields.show(it) }.filter { it.isNotEmpty() }.distinct()
            return if (ks.isEmpty()) listOf("") else ks
        }
        val s = Fields.show(x)
        return listOf(s)
    }

    /** Grupele ordonate: întâi cele din `order`, apoi restul crescător; grupul gol la sfârșit. */
    fun groups(paths: List<String>, col: VCol, env: Env, order: String): List<Pair<String, List<String>>> {
        val map = LinkedHashMap<String, MutableList<String>>()
        for (p in paths) for (k in groupKeys(cell(col, p, env))) map.getOrPut(k) { ArrayList() }.add(p)
        val pref = splitTop(order).map { it.trim() }
        val keys = map.keys.toList()
        val first = ArrayList<String>()
        for (o in pref) keys.firstOrNull { it.equals(o, true) && it !in first }?.let { first.add(it) }
        val rest = keys.filter { it !in first }.sortedWith { x, y -> cmpKey(x, y, false) }
        return (first + rest).map { it to map[it]!!.toList() }
    }

    private fun head(k: String, count: Int): String = "@t_group_head|" + (if (k.isEmpty()) "@t_none" else arg(k)) + "|" + count

    private fun parts(c: List<VCol>, p: String, env: Env, skip: VCol? = null): String {
        val l = ArrayList<String>()
        for (x in c) {
            if (x === skip || isName(x)) continue
            val s = Fields.show(cell(x, p, env))
            if (s.isNotEmpty()) l.add(if (x.name != null) s else x.label + ": " + s)
        }
        return l.joinToString(" · ")
    }

    private fun none(title: String): Report = Report(title, listOf(RB.L(listOf(RItem("@m_no_notes")))))

    // ------------------------------------------------------------------ tabel

    fun table(c: Ctx, m: Map<String, String>): Report {
        val title = "@c_view_table"
        val env = Env(c.vault, c.today, c.lang)
        val user = cols(m)
        val shown = shown(user)
        val paths = select(c.vault, m, env, shown)
        if (paths.isEmpty()) return none(title)
        fun block(ps: List<String>): RB.T = RB.T(shown.map { if (it.label.startsWith("@")) it.label else raw(it.label) }, ps.map { p -> shown.map { x -> Fields.show(cell(x, p, env)) } }, ps)
        val blocks = ArrayList<RB>()
        val g = a(m, "group")
        if (g.isEmpty()) blocks.add(block(paths)) else {
            val gc = parseCol(g)
            for ((k, ps) in groups(paths, gc, env, a(m, "order"))) { blocks.add(RB.H(head(k, ps.size))); blocks.add(block(ps)) }
        }
        val op = a(m, "summary")
        if (op.isNotEmpty() && op != "none") {
            val items = ArrayList<RItem>()
            for (x in shown) {
                if (isName(x)) continue
                val vals = paths.map { cell(x, it, env) }
                if (op in numericOps && vals.none { Fields.number(it) != null }) continue
                if (op in dateOps && vals.none { Fields.date(it) != null }) continue
                val r = try { Agg.apply(op, vals) } catch (e: Exception) { null }
                items.add(RItem(raw(x.label), sub = "@t_op_$op|" + arg(Fields.show(r))))
            }
            if (items.isNotEmpty()) blocks.add(RB.L(items))
        }
        return Report(title, blocks)
    }

    // ------------------------------------------------------------------ listă și galerie

    private fun excerpt(v: Vault, p: String): String {
        for (l in Md.body(v.text(p) ?: "").split("\n")) {
            val t = l.trim()
            if (t.isEmpty() || t.startsWith("#") || t.startsWith("---") || t.startsWith("%%") || t.startsWith("```")) continue
            val s = t.replace(Regex("""!?\[\[([^\]|]*\|)?([^\]]*)]]"""), "$2").replace(Regex("""[*_`>]"""), "").trim()
            if (s.isEmpty()) continue
            return if (s.length > 120) s.substring(0, 117) + "…" else s
        }
        return ""
    }

    fun list(c: Ctx, m: Map<String, String>, gallery: Boolean): Report {
        val title = if (gallery) "@c_view_gallery" else "@c_view_list"
        val env = Env(c.vault, c.today, c.lang)
        val user = cols(m)
        val paths = select(c.vault, m, env, shown(user))
        if (paths.isEmpty()) return none(title)
        fun items(ps: List<String>): RB.L = RB.L(ps.map { p ->
            var sub = parts(user, p, env)
            if (gallery) { val e = excerpt(c.vault, p); if (e.isNotEmpty()) sub = if (sub.isEmpty()) e else "$sub\n$e" }
            RItem(raw(Md.baseName(p)), path = p, sub = raw(sub))
        })
        val blocks = ArrayList<RB>()
        val g = a(m, "group")
        if (g.isEmpty()) blocks.add(items(paths)) else {
            for ((k, ps) in groups(paths, parseCol(g), env, a(m, "order"))) { blocks.add(RB.H(head(k, ps.size))); blocks.add(items(ps)) }
        }
        return Report(title, blocks)
    }

    // ------------------------------------------------------------------ tablă

    fun board(c: Ctx, m: Map<String, String>, again: Act): Out {
        val title = "@c_view_board"
        val g = a(m, "group")
        if (g.isEmpty()) return Out.Fail("@m_no_group")
        val env = Env(c.vault, c.today, c.lang)
        val gc = parseCol(g)
        val user = cols(m)
        val paths = select(c.vault, m, env, shown(user))
        if (paths.isEmpty()) return Out.Show(none(title))
        val gs = groups(paths, gc, env, a(m, "order"))
        val keys = gs.map { it.first }
        val movable = gc.name != null && !gc.name.lowercase().startsWith("file.")
        val cards = gs.map { (k, ps) ->
            val i = keys.indexOf(k)
            val next = keys[(i + 1) % keys.size]
            (if (k.isEmpty()) "@t_none" else raw(k)) to ps.map { p ->
                val multi = cell(gc, p, env) is List<*>
                val act = if (movable && !multi && keys.size > 1) Act("act_set_prop", mapOf("path" to p, "key" to gc.name!!, "value" to next, "again" to enc(again.args + ("cmd" to again.cmd)))) else null
                RItem(raw(Md.baseName(p)), path = p, sub = raw(parts(user, p, env, gc)), act = act)
            }
        }
        val blocks = ArrayList<RB>()
        if (movable && keys.size > 1) blocks.add(RB.L(listOf(RItem("@t_board_hint"))))
        blocks.add(RB.Board(cards))
        return Out.Show(Report(title, blocks))
    }

    // ------------------------------------------------------------------ calendar

    private fun dates(x: Any?): List<String> = (if (x is List<*>) x else listOf(x)).mapNotNull { Fields.date(it) }

    fun calendar(c: Ctx, m: Map<String, String>, again: Act): Report {
        val title = "@c_view_calendar"
        val env = Env(c.vault, c.today, c.lang)
        val field = a(m, "date").ifEmpty { "date" }
        val dc = parseCol(field)
        val start = Periodic.month(a(m, "month"), c.today) ?: DateX.startOfMonth(c.today)
        val cd = DateX.parse(start)!!
        val ym = start.substring(0, 7)
        val paths = select(c.vault, m, env, listOf(dc))
        val byDay = LinkedHashMap<String, MutableList<String>>()
        for (p in paths) for (d in dates(cell(dc, p, env))) if (d.startsWith(ym)) { val l = byDay.getOrPut(d) { ArrayList() }; if (p !in l) l.add(p) }
        val cells = ArrayList<RCell>()
        for (i in 0 until DateX.weekday(start) - 1) cells.add(RCell(""))
        for (d in 1..DateX.daysIn(cd.y, cd.m)) {
            val date = ym + "-" + DateX.pad(d, 2)
            val l = byDay[date].orEmpty()
            val label = if (date == c.today) "[$d]" else d.toString()
            val path = if (l.size == 1) l[0] else null
            val act = if (l.size > 1) Act("act_view_day", mapOf("date" to date, "ids" to l.joinToString("\u001e"))) else null
            cells.add(RCell(label, l.size, path, act))
        }
        fun nav(delta: Int): Act = Act(again.cmd, again.args + ("month" to DateX.startOfMonth(DateX.addMonths(start, delta)).substring(0, 7)))
        val listItems = byDay.entries.sortedBy { it.key }.flatMap { (d, l) -> l.map { p -> RItem(raw(Md.baseName(p)), path = p, sub = d) } }
        val blocks = ArrayList<RB>()
        blocks.add(RB.H("@t_my|@t_m${cd.m}|" + cd.y))
        blocks.add(RB.Grid((1..7).map { "@t_wd$it" }, cells))
        blocks.add(RB.L(listOf(RItem("@t_prev_month", act = nav(-1)), RItem("@t_next_month", act = nav(1)), RItem("@t_this_month", act = Act(again.cmd, again.args + ("month" to ""))))))
        if (listItems.isNotEmpty()) blocks.add(RB.L(listItems))
        return Report(title, blocks)
    }

    fun day(c: Ctx, m: Map<String, String>): Report {
        val ids = (m["ids"] ?: "").split("\u001e").filter { it.isNotEmpty() && c.vault.text(it) != null }
        return Report("@c_view_calendar", listOf(RB.H(a(m, "date")), RB.L(ids.map { RItem(raw(Md.baseName(it)), path = it) })))
    }

    // ------------------------------------------------------------------ cronologie

    fun timeline(c: Ctx, m: Map<String, String>): Report {
        val title = "@c_view_timeline"
        val env = Env(c.vault, c.today, c.lang)
        val sc = parseCol(a(m, "date").ifEmpty { "start" })
        val ec = parseCol(a(m, "end").ifEmpty { "end" })
        val paths = select(c.vault, m, env, listOf(sc, ec))
        class Row(val p: String, val s: Int, val e: Int, val sd: String, val ed: String)
        val rows = ArrayList<Row>()
        for (p in paths) {
            val s = dates(cell(sc, p, env)).firstOrNull() ?: continue
            val e = dates(cell(ec, p, env)).firstOrNull() ?: s
            var x = DateX.ed(s)!!; var y = DateX.ed(e)!!
            var sd = s; var ed = e
            if (y < x) { val t = x; x = y; y = t; val u = sd; sd = ed; ed = u }
            rows.add(Row(p, x, y, sd, ed))
        }
        if (rows.isEmpty()) return none(title)
        val keys = sortKeys(a(m, "sort"), listOf(sc, ec))
        val ordered = if (keys.isEmpty()) rows.sortedWith { r1, r2 -> if (r1.s != r2.s) r1.s.compareTo(r2.s) else r1.p.compareTo(r2.p) } else rows
        val lo = ordered.minOf { it.s }; val hi = ordered.maxOf { it.e }
        val span = hi - lo + 1
        val w = 36
        fun pos(d: Int): Int = ((d - lo).toLong() * w / span).toInt().coerceIn(0, w - 1)
        val nameW = ordered.maxOf { Md.baseName(it.p).length }.coerceIn(4, 18)
        fun pad(s: String): String = (if (s.length > nameW) s.substring(0, nameW - 1) + "…" else s).padEnd(nameW)
        val sb = StringBuilder()
        val a0 = DateX.str(lo); val b0 = DateX.str(hi)
        sb.append(" ".repeat(nameW + 1)).append(a0).append(" ".repeat((w - a0.length - b0.length).coerceAtLeast(1))).append(b0).append("\n")
        val te = DateX.ed(c.today)
        if (te != null && te in lo..hi) sb.append(" ".repeat(nameW + 1)).append(" ".repeat(pos(te))).append("▼ ").append(c.today).append("\n")
        for (r in ordered) {
            val s = pos(r.s); val e = maxOf(s, ((r.e - lo + 1).toLong() * w / span).toInt().coerceIn(1, w) - 1)
            sb.append(pad(Md.baseName(r.p))).append(" ").append("░".repeat(s)).append("█".repeat(e - s + 1)).append("░".repeat(w - 1 - e)).append("\n")
        }
        val items = ordered.map { RItem(raw(Md.baseName(it.p)), path = it.p, sub = if (it.sd == it.ed) it.sd else it.sd + " → " + it.ed) }
        return Report(title, listOf(RB.Mono(sb.toString().trimEnd()), RB.L(items)))
    }

    // ------------------------------------------------------------------ grafic

    private fun f2(d: Double): String = Fields.num(Math.round(d * 100) / 100.0)

    fun chart(c: Ctx, m: Map<String, String>): Out {
        val title = "@c_view_chart"
        val g = a(m, "group")
        if (g.isEmpty()) return Out.Fail("@m_no_group")
        val env = Env(c.vault, c.today, c.lang)
        val gc = parseCol(g)
        val vc = if (a(m, "value").isEmpty()) null else parseCol(a(m, "value"))
        val op = a(m, "op").ifEmpty { "count" }
        val kind = a(m, "kind").ifEmpty { "bar" }
        val paths = select(c.vault, m, env, listOfNotNull(gc, vc))
        if (paths.isEmpty()) return Out.Show(none(title))
        val map = LinkedHashMap<String, MutableList<Any?>>()
        for (p in paths) for (k in groupKeys(cell(gc, p, env))) map.getOrPut(k) { ArrayList() }.add(if (vc != null) cell(vc, p, env) else p)
        var entries = map.map { (k, vals) -> k to (if (vc == null) vals.size.toDouble() else Fields.number(Agg.apply(op, vals)) ?: 0.0) }
        val sort = a(m, "sort").ifEmpty { if (kind == "line") "key" else "-value" }.lowercase()
        entries = when (sort) {
            "value" -> entries.sortedWith { x, y -> val d = x.second.compareTo(y.second); if (d != 0) d else cmpKey(x.first, y.first, false) }
            "-value", "value_desc" -> entries.sortedWith { x, y -> val d = y.second.compareTo(x.second); if (d != 0) d else cmpKey(x.first, y.first, false) }
            "-key", "key_desc" -> entries.sortedWith { x, y -> cmpKey(x.first, y.first, true) }
            else -> entries.sortedWith { x, y -> cmpKey(x.first, y.first, false) }
        }
        val labelW = entries.maxOf { it.first.ifEmpty { "—" }.length }.coerceIn(1, 16)
        fun lab(k: String): String { val s = k.ifEmpty { "—" }; return (if (s.length > labelW) s.substring(0, labelW - 1) + "…" else s).padEnd(labelW) }
        val total = entries.sumOf { it.second }
        val maxV = entries.maxOf { it.second }
        val w = 24
        val sb = StringBuilder()
        if (kind == "line") {
            val lo = entries.minOf { it.second }
            val ticks = "▁▂▃▄▅▆▇█"
            val spark = entries.map { e -> if (maxV == lo) ticks[3] else ticks[Math.round((e.second - lo) / (maxV - lo) * 7).toInt().coerceIn(0, 7)] }.joinToString("")
            sb.append(spark).append("\n")
            for (e in entries) sb.append(lab(e.first)).append("  ").append(f2(e.second)).append("\n")
        } else {
            for (e in entries) {
                val share = if (total == 0.0) 0.0 else e.second / total
                val len = if (kind == "pie") Math.round(share * w).toInt() else if (maxV <= 0.0) 0 else Math.round(e.second / maxV * w).toInt()
                val bar = "█".repeat(len.coerceIn(0, w)) + "░".repeat((w - len).coerceIn(0, w))
                sb.append(lab(e.first)).append(" ").append(bar).append(" ")
                if (kind == "pie") sb.append(Math.round(share * 100)).append("%  (").append(f2(e.second)).append(")") else sb.append(f2(e.second))
                sb.append("\n")
            }
        }
        return Out.Show(Report(title, listOf(RB.Mono(sb.toString().trimEnd()))))
    }

    // ------------------------------------------------------------------ pivot

    fun pivot(c: Ctx, m: Map<String, String>): Out {
        val title = "@c_view_pivot"
        if (a(m, "rows").isEmpty() || a(m, "columns").isEmpty()) return Out.Fail("@m_no_group")
        val env = Env(c.vault, c.today, c.lang)
        val rc = parseCol(a(m, "rows")); val cc = parseCol(a(m, "columns"))
        val vc = if (a(m, "value").isEmpty()) null else parseCol(a(m, "value"))
        val op = a(m, "op").ifEmpty { "count" }
        val paths = select(c.vault, m, env, listOfNotNull(rc, cc, vc))
        if (paths.isEmpty()) return Out.Show(none(title))
        val cells = HashMap<String, MutableList<Any?>>()
        val rks = LinkedHashSet<String>(); val cks = LinkedHashSet<String>()
        for (p in paths) {
            val v = if (vc != null) cell(vc, p, env) else p
            for (r in groupKeys(cell(rc, p, env))) for (k in groupKeys(cell(cc, p, env))) { rks.add(r); cks.add(k); cells.getOrPut(r + "\u001f" + k) { ArrayList() }.add(v) }
        }
        val rows = rks.toList().sortedWith { x, y -> cmpKey(x, y, false) }
        val colsK = cks.toList().sortedWith { x, y -> cmpKey(x, y, false) }
        fun fmt(vals: List<Any?>): String = if (vals.isEmpty()) "" else Fields.show((Agg.apply(op, vals).let { r -> if (r is Double) Math.round(r * 100) / 100.0 else r }))
        val body = ArrayList<List<String>>()
        for (r in rows) {
            val all = ArrayList<Any?>()
            val line = ArrayList<String>()
            line.add(r.ifEmpty { "—" })
            for (k in colsK) { val l = cells[r + "\u001f" + k].orEmpty(); all.addAll(l); line.add(fmt(l)) }
            line.add(fmt(all)); body.add(line)
        }
        val foot = ArrayList<String>(); foot.add("Σ")
        val every = ArrayList<Any?>()
        for (k in colsK) { val l = ArrayList<Any?>(); for (r in rows) l.addAll(cells[r + "\u001f" + k].orEmpty()); every.addAll(l); foot.add(fmt(l)) }
        foot.add(fmt(every)); body.add(foot)
        val head = listOf(raw(rc.label)) + colsK.map { raw(it.ifEmpty { "—" }) } + listOf("@t_col_total")
        return Out.Show(Report(title, listOf(RB.T(head, body))))
    }

    // ------------------------------------------------------------------ interogare

    fun query(c: Ctx, q: String): Out {
        val r = try { Query.run(c.vault, q) } catch (e: Exception) { return Out.Fail("@m_bad_query") }
        val title = "@c_view_query"
        if (r.rows.isEmpty()) return Out.Show(none(title))
        return Out.Show(when (r.kind) {
            "table" -> Report(title, listOf(RB.T(r.columns.map { raw(it) }, r.rows, r.paths)))
            "tasks" -> Report(title, listOf(RB.L(r.rows.mapIndexed { i, row -> RItem(raw(row[0]), path = r.paths[i], sub = raw(row[1])) })))
            else -> Report(title, listOf(RB.L(r.paths.map { RItem(raw(Md.baseName(it)), path = it) })))
        })
    }

    // ------------------------------------------------------------------ rulare după tip

    fun run(type: String, c: Ctx, m: Map<String, String>, again: Act): Out = try {
        when (type) {
            "table" -> Out.Show(table(c, m))
            "list" -> Out.Show(list(c, m, false))
            "gallery" -> Out.Show(list(c, m, true))
            "board" -> board(c, m, again)
            "calendar" -> Out.Show(calendar(c, m, again))
            "timeline" -> Out.Show(timeline(c, m))
            "chart" -> chart(c, m)
            "pivot" -> pivot(c, m)
            "query" -> query(c, a(m, "query"))
            else -> Out.Fail("?")
        }
    } catch (e: FormulaError) { Out.Fail("@m_bad_formula|" + arg(e.message ?: "")) }

    // ------------------------------------------------------------------ vederi salvate

    const val DIR = "Views/"
    private val saveKeys = listOf("scope", "filter", "cols", "sort", "group", "limit", "summary", "order", "date", "end", "month", "value", "op", "kind", "rows", "columns", "query")

    fun path(name: String): String = DIR + Names.file(name) + ".md"

    /** Textul notei unei vederi salvate: tipul în proprietăți, alegerile într-un bloc ` ```view `. */
    fun defNote(type: String, m: Map<String, String>, name: String): String {
        val sb = StringBuilder()
        sb.append("---\nmindstorm-view: ").append(type).append("\n---\n\n# ").append(name).append("\n\n```view\n")
        for (k in saveKeys) { val x = a(m, k); if (x.isNotEmpty() && k != "month") sb.append(k).append(": ").append(x.replace("\n", " ")).append("\n") }
        sb.append("```\n")
        return sb.toString()
    }

    fun names(v: Vault): List<String> = v.paths.filter { it.startsWith(DIR) && v.text(it)?.let { t -> Md.frontmatter(t).first.containsKey("mindstorm-view") } == true }.map { Md.baseName(it) }.sorted()

    /** (tip, alegeri) ale unei vederi salvate. */
    fun read(v: Vault, name: String): Pair<String, Map<String, String>>? {
        val p = v.paths.firstOrNull { it.startsWith(DIR) && Md.baseName(it).equals(name, true) } ?: return null
        val t = v.text(p) ?: return null
        val type = Md.frontmatter(t).first["mindstorm-view"]?.toString() ?: return null
        val m = LinkedHashMap<String, String>()
        var inside = false
        for (l in t.split("\n")) {
            if (l.trim() == "```view") { inside = true; continue }
            if (inside && l.trim() == "```") break
            if (inside) { val i = l.indexOf(": "); if (i > 0) m[l.substring(0, i).trim()] = l.substring(i + 2).trim() }
        }
        return type to m
    }

    // ------------------------------------------------------------------ raport -> Markdown

    fun linkTo(v: Vault, p: String): String {
        val b = Md.baseName(p)
        return if (v.paths.count { Md.baseName(it) == b } > 1) p.removeSuffix(".md") else b
    }

    private fun esc(s: String): String = s.replace("|", "\\|").replace("\n", " ")

    fun markdown(v: Vault, r: Report, tr: (String) -> String): String {
        val sb = StringBuilder()
        fun item(i: RItem): String {
            val t = tr(i.text)
            val s = tr(i.sub)
            val name = if (i.path != null) "[[" + linkTo(v, i.path) + "]]" else t
            return name + (if (s.isNotEmpty()) " — " + s.replace("\n", " · ") else "")
        }
        for (b in r.blocks) when (b) {
            is RB.H -> sb.append("**").append(tr(b.text)).append("**\n\n")
            is RB.L -> { for (i in b.items) sb.append("- ").append(item(i)).append("\n"); sb.append("\n") }
            is RB.T -> {
                sb.append("| ").append(b.cols.joinToString(" | ") { esc(tr(it)) }).append(" |\n")
                sb.append("|").append(b.cols.joinToString("|") { "---" }).append("|\n")
                for ((i, row) in b.rows.withIndex()) {
                    val p = b.paths.getOrNull(i)
                    sb.append("| ").append(row.mapIndexed { j, x -> if (j == 0 && p != null) "[[" + linkTo(v, p) + "]]" else esc(x) }.joinToString(" | ")).append(" |\n")
                }
                sb.append("\n")
            }
            is RB.Board -> for ((n, items) in b.cols) { sb.append("**").append(tr(n)).append("**\n"); for (i in items) sb.append("- ").append(item(i)).append("\n"); sb.append("\n") }
            is RB.Mono -> sb.append("```\n").append(b.text).append("\n```\n\n")
            is RB.Grid, is RB.Diff -> {}
        }
        return sb.toString().trimEnd() + "\n"
    }

    // ------------------------------------------------------------------ instantanee în note

    private fun startMark(name: String) = "%% view:$name:start %%"
    private fun endMark(name: String) = "%% view:$name:end %%"

    fun snapshotBlock(c: Ctx, name: String): String? {
        val (type, m) = read(c.vault, name) ?: return null
        val out = run(type, c, m, Act("view_run", mapOf("name" to name)))
        val r = (out as? Out.Show)?.report ?: return null
        return startMark(name) + "\n" + markdown(c.vault, r, c.tr).trimEnd() + "\n" + endMark(name)
    }

    /** Pune blocul instantaneu al vederii în text: înlocuiește blocul existent cu același nume sau îl inserează la `at`. */
    fun place(text: String, name: String, block: String, at: Int): String {
        val s = text.indexOf(startMark(name))
        val e = text.indexOf(endMark(name))
        if (s >= 0 && e > s) return text.substring(0, s) + block + text.substring(e + endMark(name).length)
        val i = at.coerceIn(0, text.length)
        return text.substring(0, i) + block + "\n" + text.substring(i)
    }

    private val markRe = Regex("""%% view:(.+?):start %%""")

    fun snapshotNames(text: String): List<String> = markRe.findAll(text).map { it.groupValues[1] }.toList().distinct()

    /** Reface toate blocurile instantanee dintr-un text; returnează textul nou. */
    fun refresh(c: Ctx, text: String): String {
        var t = text
        for (n in snapshotNames(text)) { val b = snapshotBlock(c, n); if (b != null) t = place(t, n, b, 0) }
        return t
    }
}
