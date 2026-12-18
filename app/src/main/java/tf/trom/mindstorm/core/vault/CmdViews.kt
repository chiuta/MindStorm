package tf.trom.mindstorm.core.vault

/** Comenzile vederilor: tabel, listă, tablă, calendar, galerie, cronologie, grafic, pivot, formule, relații, vederi salvate, interogări, câmpuri în text, table kanban, tipuri de note. */
object CmdViews {
    private val YESNO = listOf("no", "yes")
    private val noParams: (Ctx) -> List<Param> = { emptyList() }

    private fun note(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, true, params, run)) }
    private fun glob(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, false, params, run)) }

    private fun arg(a: Map<String, String>, k: String): String = (a[k] ?: "").trim()

    private val summaryChoices = listOf("") + Views.opChoices + listOf("earliest", "latest")
    private val chartSort = listOf("", "key", "key_desc", "value", "value_desc")

    private fun param(k: String, type: String): Param = when (k) {
        "summary" -> Param(k, "", summaryChoices)
        "op" -> Param(k, "count", Views.opChoices)
        "kind" -> Param(k, "bar", listOf("bar", "pie", "line"))
        "sort" -> if (type == "chart") Param(k, "", chartSort) else Param(k)
        "date" -> Param(k, if (type == "timeline") "start" else "date")
        "end" -> Param(k, "end")
        else -> Param(k)
    }

    private val viewKeys = listOf(
        "table" to listOf("scope", "filter", "cols", "sort", "group", "order", "limit", "summary"),
        "list" to listOf("scope", "filter", "cols", "sort", "group", "order", "limit"),
        "board" to listOf("scope", "filter", "group", "order", "cols", "sort", "limit"),
        "calendar" to listOf("scope", "filter", "date", "month"),
        "gallery" to listOf("scope", "filter", "cols", "sort", "group", "order", "limit"),
        "timeline" to listOf("scope", "filter", "date", "end", "sort", "limit"),
        "chart" to listOf("scope", "filter", "group", "value", "op", "kind", "sort", "limit"),
        "pivot" to listOf("scope", "filter", "rows", "columns", "value", "op"),
    )

    private fun wikiOf(v: Vault, p: String): String = "[[" + Views.linkTo(v, p) + "]]"

    /** Textul unei valori de proprietate scrise în YAML: liste, numere, text. */
    private fun yaml(x: Any?): String = when (x) {
        is List<*> -> Props.list(x.map { Fields.show(it) })
        is Double -> Fields.num(x)
        is Boolean -> if (x) "true" else "false"
        else -> Props.scalar(Fields.show(x))
    }

    // ---- nume de tipuri ----
    private const val TYPES = "Types/"
    private fun typeNames(v: Vault): List<String> = v.paths.filter { it.startsWith(TYPES) }.map { Md.baseName(it) }.sorted()
    private fun tagOf(name: String): String = name.trim().lowercase().replace(Regex("""\s+"""), "-")
    private fun typePath(v: Vault, name: String): String? = v.paths.firstOrNull { it.startsWith(TYPES) && Md.baseName(it).equals(name.trim(), true) }
    private val reserved = setOf("tags", "tag", "aliases", "type")

    /** Câmpurile unui tip: cheile din proprietățile notei-tip, cu valorile implicite (text gol = fără valoare). */
    private fun typeFields(v: Vault, name: String): List<Pair<String, Any?>> {
        val p = typePath(v, name) ?: return emptyList()
        return (v.info(p)?.props ?: emptyMap()).filter { it.key.lowercase() !in reserved && !it.key.startsWith("mindstorm-") }.map { it.key to it.value }
    }

    private fun kanbanReport(v: Vault, path: String): Report {
        val cols = Kanban.parse(v.text(path) ?: "")
        val board = cols.mapIndexed { i, c ->
            val next = (i + 1) % cols.size
            Views.raw(c.name) to c.cards.mapIndexed { j, card ->
                RItem(Views.raw(card), act = if (cols.size > 1) Act("act_kanban_move", mapOf("path" to path, "from" to "$i", "card" to "$j", "to" to "$next")) else null)
            }
        }
        val blocks = ArrayList<RB>()
        if (cols.size > 1) blocks.add(RB.L(listOf(RItem("@t_kanban_hint"))))
        blocks.add(RB.Board(board))
        return Report("@c_kanban_view", blocks)
    }

    private fun viewCmds(l: MutableList<Cmd>) {
        for ((type, keys) in viewKeys) {
            glob(l, "view_$type", "view_$type", { keys.map { param(it, type) } + Param("save") }) { c, a ->
                val again = Act("view_$type", a.filterKeys { it != "save" })
                val save = arg(a, "save")
                if (save.isEmpty()) Views.run(type, c, a, again) else {
                    val out = Views.run(type, c, a, again)
                    if (out is Out.Fail) out else Out.Put(write = listOf(Views.path(save) to Views.defNote(type, a, Names.file(save))), msg = "@m_view_saved|" + Views.arg(Names.file(save)), then = again)
                }
            }
        }
        // mutarea unui card între coloane: schimbă proprietatea de grupare
        glob(l, "act_set_prop", "view_board", { listOf(Param("path"), Param("key"), Param("value"), Param("again")) }) { c, a ->
            val p = arg(a, "path")
            val t = c.vault.text(p) ?: return@glob Out.Fail("@m_no_target")
            val key = c.vault.info(p)?.props?.keys?.firstOrNull { it.equals(arg(a, "key"), true) } ?: arg(a, "key")
            val value = arg(a, "value")
            val nt = if (value.isEmpty()) Props.remove(t, key) else Props.set(t, key, Props.scalar(value))
            val ag = Views.dec(a["again"] ?: "")
            val cmd = ag["cmd"]
            Out.Put(write = listOf(p to nt), then = if (cmd != null) Act(cmd, ag.filterKeys { it != "cmd" }) else null)
        }
        glob(l, "act_view_day", "view_calendar", { listOf(Param("date"), Param("ids")) }) { c, a -> Out.Show(Views.day(c, a)) }
    }

    private fun savedCmds(l: MutableList<Cmd>) {
        glob(l, "view_run", "view_saved", { c -> listOf(Param("name", "", Views.names(c.vault))) }) { c, a ->
            val name = arg(a, "name")
            val (type, m) = Views.read(c.vault, name) ?: return@glob Out.Fail("@m_no_view")
            val over = a.filterKeys { it == "month" }
            Views.run(type, c, m + over, Act("view_run", mapOf("name" to name)))
        }
        glob(l, "views_saved", "view_saved", noParams) { c, _ ->
            val names = Views.names(c.vault)
            if (names.isEmpty()) Out.Show(Report("@c_views_saved", listOf(RB.L(listOf(RItem("@t_no_views"))))))
            else Out.Show(Report("@c_views_saved", listOf(RB.L(names.map { n ->
                val p = c.vault.paths.first { it.startsWith(Views.DIR) && Md.baseName(it) == n }
                RItem(Views.raw(n), path = p, sub = Views.raw(Views.read(c.vault, n)?.first ?: ""), act = Act("view_run", mapOf("name" to n)))
            }))))
        }
        glob(l, "view_delete", "view_saved", { c -> listOf(Param("name", "", Views.names(c.vault)), Param("confirm", "no", YESNO)) }) { c, a ->
            if (arg(a, "confirm") != "yes") return@glob Out.Fail("@m_confirm")
            val p = c.vault.paths.firstOrNull { it.startsWith(Views.DIR) && Md.baseName(it).equals(arg(a, "name"), true) } ?: return@glob Out.Fail("@m_no_view")
            Out.Put(delete = listOf(p), msg = "@m_deleted|" + Views.arg(Md.baseName(p)))
        }
        note(l, "view_snapshot", "view_saved", { c -> listOf(Param("name", "", Views.names(c.vault))) }) { c, a ->
            val name = arg(a, "name")
            val block = Views.snapshotBlock(c, name) ?: return@note Out.Fail("@m_no_view")
            val nt = Views.place(c.text, name, block, c.e)
            val end = nt.indexOf("%% view:$name:end %%").let { if (it < 0) c.e else it + "%% view:$name:end %%".length }
            Out.Edit(nt, end, end)
        }
        note(l, "view_refresh", "view_saved", noParams) { c, _ ->
            val nt = Views.refresh(c, c.text)
            if (nt == c.text) Out.Msg("@m_nothing_changed") else Out.Edit(nt, c.s.coerceAtMost(nt.length), c.e.coerceAtMost(nt.length))
        }
        glob(l, "view_refresh_all", "view_saved", noParams) { c, _ ->
            val w = ArrayList<Pair<String, String>>()
            for (p in c.vault.paths) {
                val t = c.vault.text(p) ?: continue
                if (!t.contains("%% view:")) continue
                val nt = Views.refresh(c, t)
                if (nt != t) w.add(p to nt)
            }
            if (w.isEmpty()) Out.Msg("@m_nothing_changed") else Out.Put(write = w, msg = "@m_props_changed|${w.size}")
        }
    }

    private val helpGroups = listOf(
        "logic" to listOf("if", "empty", "coalesce", "not", "type"),
        "math" to listOf("abs", "round", "floor", "ceil", "sqrt", "pow", "mod", "sign", "min", "max", "sum", "avg", "median", "number", "ln"),
        "text" to listOf("length", "lower", "upper", "trim", "capitalize", "concat", "join", "replace", "contains", "startsWith", "endsWith", "substring", "split", "repeat", "padStart", "indexOf", "format", "test", "regexReplace"),
        "list" to listOf("count", "first", "last", "sort", "reverse", "unique", "at", "slice"),
        "date" to listOf("today", "date", "dateAdd", "dateBetween", "year", "month", "day", "weekday", "week", "quarter", "formatDate", "startOf", "endOf"),
        "rel" to listOf("prop", "rel", "reverse_rel", "rollup", "link"),
        "ops" to Agg.ops,
        "fields" to listOf("file.name", "file.path", "file.folder", "file.tags", "file.links", "file.inlinks", "file.aliases", "file.words", "file.size", "file.tasks", "file.tasks_open", "file.headings", "file.day", "{name with spaces}"),
    )

    private fun formulaCmds(l: MutableList<Cmd>) {
        fun env(c: Ctx): Env { val e = Env(c.vault, c.today, c.lang); e.path = c.path ?: ""; return e }
        fun eval(c: Ctx, src: String): Any? = Formula.run(src, env(c))
        glob(l, "calc", "formulas", { c -> listOf(Param("expr", c.text.substring(c.s.coerceIn(0, c.text.length), c.e.coerceIn(0, c.text.length)))) }) { c, a ->
            val src = arg(a, "expr")
            if (src.isEmpty()) return@glob Out.Fail("@m_no_formula")
            try { val r = Fields.show(eval(c, src)); Out.Msg(if (r.isEmpty()) "∅" else Views.raw(r)) } catch (e: FormulaError) { Out.Fail("@m_bad_formula|" + Views.arg(e.message ?: "")) }
        }
        note(l, "calc_insert", "formulas", { c -> listOf(Param("expr", c.text.substring(c.s.coerceIn(0, c.text.length), c.e.coerceIn(0, c.text.length)))) }) { c, a ->
            val src = arg(a, "expr")
            if (src.isEmpty()) return@note Out.Fail("@m_no_formula")
            try {
                val r = Fields.show(eval(c, src))
                val s = c.s.coerceIn(0, c.text.length); val e = c.e.coerceIn(s, c.text.length)
                Out.Edit(c.text.substring(0, s) + r + c.text.substring(e), s + r.length, s + r.length)
            } catch (e: FormulaError) { Out.Fail("@m_bad_formula|" + Views.arg(e.message ?: "")) }
        }
        glob(l, "formula_help", "formulas", noParams) { _, _ ->
            val blocks = ArrayList<RB>()
            for ((g, names) in helpGroups) { blocks.add(RB.H("@t_fn_$g")); blocks.add(RB.Mono(names.joinToString("  "))) }
            blocks.add(RB.H("@t_fn_examples"))
            blocks.add(RB.Mono("Total = price * qty\nDays = dateBetween(due, today())\n=if(status == \"done\", \"✓\", \"…\")\nBudget = rollup(\"projects\", \"cost\", \"sum\")\nWeek = formatDate(due, \"YYYY-[W]WW\")"))
            Out.Show(Report("@c_formula_help", blocks))
        }
    }

    private fun relationCmds(l: MutableList<Cmd>) {
        note(l, "relations_report", "relations", noParams) { c, _ ->
            val v = c.vault; val me = c.path!!
            val blocks = ArrayList<RB>()
            for ((k, x) in Fields.all(v, me)) {
                val ps = Fields.links(v, x, me)
                if (ps.isNotEmpty()) { blocks.add(RB.H(Views.raw(k))); blocks.add(RB.L(ps.map { RItem(Views.raw(Md.baseName(it)), path = it) })) }
            }
            val back = LinkedHashMap<String, MutableList<String>>()
            for (p in v.paths) {
                if (p == me) continue
                for ((k, x) in Fields.all(v, p)) if (Fields.links(v, x, p).contains(me)) back.getOrPut(k) { ArrayList() }.add(p)
            }
            for ((k, ps) in back.entries.sortedBy { it.key.lowercase() }) { blocks.add(RB.H("@t_rel_back|" + Views.arg(k))); blocks.add(RB.L(ps.map { RItem(Views.raw(Md.baseName(it)), path = it) })) }
            if (blocks.isEmpty()) blocks.add(RB.L(listOf(RItem("@t_rel_none"))))
            Out.Show(Report("@c_relations_report", blocks))
        }
        note(l, "relation_add", "relations", { listOf(Param("key", "related"), Param("target")) }) { c, a ->
            val key = arg(a, "key")
            if (key.isEmpty()) return@note Out.Fail("@m_no_key")
            val t = c.vault.resolve(arg(a, "target").removePrefix("[[").removeSuffix("]]").trim(), c.path) ?: return@note Out.Fail("@m_no_target")
            val link = wikiOf(c.vault, t)
            val have = Props.items(c.text, key).any { Fields.links(c.vault, it, c.path).contains(t) }
            if (have) Out.Msg("@m_nothing_changed") else Out.Edit(Props.addItem(c.text, key, link), c.s, c.e)
        }
        note(l, "relation_remove", "relations", { listOf(Param("key", "related"), Param("target")) }) { c, a ->
            val key = arg(a, "key")
            if (key.isEmpty()) return@note Out.Fail("@m_no_key")
            val t = c.vault.resolve(arg(a, "target").removePrefix("[[").removeSuffix("]]").trim(), c.path) ?: return@note Out.Fail("@m_no_target")
            val items = Props.items(c.text, key)
            val rest = items.filter { !Fields.links(c.vault, it, c.path).contains(t) }
            if (rest.size == items.size) return@note Out.Msg("@m_nothing_changed")
            Out.Edit(if (rest.isEmpty()) Props.remove(c.text, key) else Props.set(c.text, key, Props.list(rest)), c.s, c.e)
        }
        glob(l, "relation_two_way", "relations", { listOf(Param("key", "project"), Param("back", "tasks"), Param("scope")) }) { c, a ->
            val key = arg(a, "key"); val back = arg(a, "back")
            if (key.isEmpty() || back.isEmpty()) return@glob Out.Fail("@m_no_key")
            val v = c.vault
            val texts = HashMap<String, String>()
            for (p in Query.scope(v, arg(a, "scope"))) {
                for (t in Fields.links(v, Fields.get(v, p, key), p)) {
                    if (t == p) continue
                    val cur = texts[t] ?: v.text(t) ?: continue
                    if (Props.items(cur, back).any { Fields.links(v, it, t).contains(p) }) continue
                    texts[t] = Props.addItem(cur, back, wikiOf(v, p))
                }
            }
            val w = texts.entries.filter { it.value != v.text(it.key) }.map { it.key to it.value }.sortedBy { it.first }
            if (w.isEmpty()) Out.Msg("@m_nothing_changed") else Out.Put(write = w, msg = "@m_props_changed|${w.size}")
        }
    }

    private fun queryCmds(l: MutableList<Cmd>) {
        glob(l, "query_run", "query", { listOf(Param("query", "table file.name, file.words from \"\" sort file.words desc limit 10")) }) { c, a -> Views.query(c, arg(a, "query")) }
        note(l, "query_insert", "query", { listOf(Param("query", "list from #tag")) }) { c, a ->
            val out = Views.query(c, arg(a, "query"))
            val r = (out as? Out.Show)?.report ?: return@note out
            val md = Views.markdown(c.vault, r, c.tr)
            val s = c.s.coerceIn(0, c.text.length); val e = c.e.coerceIn(s, c.text.length)
            Out.Edit(c.text.substring(0, s) + md + c.text.substring(e), s + md.length, s + md.length)
        }
    }

    private val wholeField = Regex("""^\s*(?:[-*+]\s+)?([\p{L}\p{N}_][\p{L}\p{N}_ \-]*?)::\s*(.*?)\s*$""")

    private fun fieldCmds(l: MutableList<Cmd>) {
        note(l, "fields_report", "inline_fields", noParams) { c, _ ->
            val all = Fields.all(c.vault, c.path!!)
            val props = c.vault.info(c.path)?.props ?: emptyMap()
            val blocks = ArrayList<RB>()
            val a1 = all.filter { props.containsKey(it.key) }
            val a2 = all.filter { !props.containsKey(it.key) }
            if (a1.isNotEmpty()) { blocks.add(RB.H("@t_fields_props")); blocks.add(RB.L(a1.map { RItem(Views.raw(it.key), sub = Views.raw(Fields.show(it.value))) })) }
            if (a2.isNotEmpty()) { blocks.add(RB.H("@t_fields_inline")); blocks.add(RB.L(a2.map { RItem(Views.raw(it.key), sub = Views.raw(Fields.show(it.value))) })) }
            if (blocks.isEmpty()) blocks.add(RB.L(listOf(RItem("@t_fields_none"))))
            Out.Show(Report("@c_fields_report", blocks))
        }
        note(l, "fields_to_props", "inline_fields", noParams) { c, _ ->
            val start = Md.frontmatter(c.text).second
            val lines = c.text.split("\n")
            val masked = Md.mask(c.text).split("\n")
            val keep = ArrayList<String>()
            val moved = LinkedHashMap<String, MutableList<Any?>>()
            for ((i, line) in lines.withIndex()) {
                val m = if (i >= start && masked[i] == line) wholeField.matchEntire(line) else null
                if (m != null && m.groupValues[2].isNotEmpty()) {
                    val x = Fields.value(m.groupValues[2])
                    if (x != null) { val cur = moved.getOrPut(m.groupValues[1].trim()) { ArrayList() }; if (x is List<*>) cur.addAll(x) else cur.add(x); continue }
                }
                keep.add(line)
            }
            if (moved.isEmpty()) return@note Out.Msg("@m_nothing_changed")
            var t = keep.joinToString("\n")
            for ((k, vals) in moved) t = Props.set(t, k, yaml(if (vals.size == 1) vals[0] else vals))
            Out.Edit(t, 0, 0)
        }
        note(l, "fields_add", "inline_fields", { listOf(Param("key"), Param("value")) }) { c, a ->
            val k = arg(a, "key")
            if (k.isEmpty()) return@note Out.Fail("@m_no_key")
            val s = c.s.coerceIn(0, c.text.length); val e = c.e.coerceIn(s, c.text.length)
            val ins = "$k:: " + arg(a, "value")
            Out.Edit(c.text.substring(0, s) + ins + c.text.substring(e), s + ins.length, s + ins.length)
        }
    }

    private fun kanbanCmds(l: MutableList<Cmd>) {
        glob(l, "kanban_new", "kanban_cmds", { listOf(Param("name"), Param("columns", "To do, Doing, Done")) }) { c, a ->
            val n = Names.file(arg(a, "name"))
            if (arg(a, "name").isEmpty()) return@glob Out.Fail("@m_no_title")
            val p = Names.path("", n)
            if (c.vault.text(p) != null) return@glob Out.Msg("@m_exists")
            val cols = Views.splitTop(arg(a, "columns")).map { Column(it, emptyList()) }.ifEmpty { listOf(Column("To do", emptyList()), Column("Doing", emptyList()), Column("Done", emptyList())) }
            Out.Put(write = listOf(p to Kanban.write(cols, n)), open = p, msg = "@m_created|" + Views.arg(n))
        }
        fun board(c: Ctx): List<Column>? = if (Kanban.isBoard(c.text)) Kanban.parse(c.text) else null
        note(l, "kanban_add_card", "kanban_cmds", { c -> listOf(Param("column", "", (if (Kanban.isBoard(c.text)) Kanban.parse(c.text).map { it.name } else emptyList())), Param("card")) }) { c, a ->
            val cols = board(c) ?: return@note Out.Fail("@m_no_board")
            if (arg(a, "card").isEmpty()) return@note Out.Fail("@m_no_title")
            val i = cols.indexOfFirst { it.name.equals(arg(a, "column"), true) }.let { if (it < 0) 0 else it }
            if (cols.isEmpty()) return@note Out.Fail("@m_no_board")
            val nc = cols.mapIndexed { j, x -> if (j == i) Column(x.name, x.cards + arg(a, "card")) else x }
            val nt = Kanban.rewrite(c.text, nc)
            Out.Edit(nt, nt.length, nt.length)
        }
        note(l, "kanban_add_column", "kanban_cmds", { listOf(Param("name")) }) { c, a ->
            val cols = board(c) ?: return@note Out.Fail("@m_no_board")
            val n = arg(a, "name")
            if (n.isEmpty()) return@note Out.Fail("@m_no_title")
            if (cols.any { it.name.equals(n, true) }) return@note Out.Msg("@m_exists")
            val nt = Kanban.rewrite(c.text, cols + Column(n, emptyList()))
            Out.Edit(nt, nt.length, nt.length)
        }
        note(l, "kanban_archive", "kanban_cmds", { c -> listOf(Param("column", "Done", (if (Kanban.isBoard(c.text)) Kanban.parse(c.text).map { it.name } else emptyList()))) }) { c, a ->
            val cols = board(c) ?: return@note Out.Fail("@m_no_board")
            val i = cols.indexOfFirst { it.name.equals(arg(a, "column"), true) }
            if (i < 0 || cols[i].cards.isEmpty()) return@note Out.Msg("@m_nothing_changed")
            val nc = cols.mapIndexed { j, x -> if (j == i) Column(x.name, emptyList()) else x }
            val ap = Names.path(Names.folder(c.path!!), Md.baseName(c.path) + " archive")
            val old = c.vault.text(ap) ?: ("# " + Md.baseName(ap) + "\n\n")
            val add = cols[i].cards.joinToString("") { "- [x] $it (${c.today})\n" }
            Out.Put(write = listOf(c.path to Kanban.rewrite(c.text, nc), ap to (old.trimEnd() + "\n" + add)), msg = "@m_archived|${cols[i].cards.size}")
        }
        note(l, "kanban_view", "kanban_cmds", noParams) { c, _ ->
            if (!Kanban.isBoard(c.text)) Out.Fail("@m_no_board") else Out.Show(kanbanReport(c.vault, c.path!!))
        }
        glob(l, "act_kanban_show", "kanban_cmds", { listOf(Param("path")) }) { c, a -> Out.Show(kanbanReport(c.vault, arg(a, "path"))) }
        glob(l, "act_kanban_move", "kanban_cmds", { listOf(Param("path"), Param("from"), Param("card"), Param("to")) }) { c, a ->
            val p = arg(a, "path")
            val t = c.vault.text(p) ?: return@glob Out.Fail("@m_no_target")
            val cols = Kanban.parse(t)
            val nc = Kanban.move(cols, arg(a, "from").toIntOrNull() ?: -1, arg(a, "card").toIntOrNull() ?: -1, arg(a, "to").toIntOrNull() ?: -1)
            Out.Put(write = listOf(p to Kanban.rewrite(t, nc)), then = Act("act_kanban_show", mapOf("path" to p)))
        }
    }

    private fun typeCmds(l: MutableList<Cmd>) {
        glob(l, "type_new", "types", { listOf(Param("name"), Param("fields", "status=todo, due, cost=0")) }) { c, a ->
            val n = Names.file(arg(a, "name"))
            if (arg(a, "name").isEmpty()) return@glob Out.Fail("@m_no_title")
            if (typePath(c.vault, n) != null) return@glob Out.Msg("@m_exists")
            var t = "# $n\n"
            for (f in Views.splitTop(arg(a, "fields"))) {
                val k = f.substringBefore('=').trim()
                if (k.isEmpty()) continue
                val x = if (f.contains('=')) f.substringAfter('=').trim() else ""
                t = Props.set(t, k, if (x.isEmpty()) "" else yaml(Fields.value(x)))
            }
            val p = Names.path(TYPES.trimEnd('/'), n)
            Out.Put(write = listOf(p to t), open = p, msg = "@m_created|" + Views.arg(n))
        }
        note(l, "type_apply", "types", { c -> listOf(Param("type", "", typeNames(c.vault))) }) { c, a ->
            val name = arg(a, "type")
            if (typePath(c.vault, name) == null) return@note Out.Fail("@m_no_type")
            var t = Props.addItem(c.text, "tags", tagOf(Md.baseName(typePath(c.vault, name)!!)))
            val have = Md.frontmatter(t).first.keys.map { it.lowercase() }.toSet()
            for ((k, x) in typeFields(c.vault, name)) if (k.lowercase() !in have) t = Props.set(t, k, if (x == null || Fields.show(x).isEmpty()) "" else yaml(x))
            if (t == c.text) Out.Msg("@m_nothing_changed") else Out.Edit(t, c.s.coerceAtMost(t.length), c.e.coerceAtMost(t.length))
        }
        fun missing(v: Vault, name: String): List<Pair<String, List<String>>> {
            val tag = tagOf(name)
            val fields = typeFields(v, name)
            return v.withTag("#$tag").filter { !it.startsWith(TYPES) }.mapNotNull { p ->
                val have = Fields.all(v, p).keys.map { it.lowercase() }.toSet()
                val miss = fields.map { it.first }.filter { it.lowercase() !in have }
                if (miss.isEmpty()) null else p to miss
            }
        }
        glob(l, "type_check", "types", noParams) { c, _ ->
            val blocks = ArrayList<RB>()
            for (n in typeNames(c.vault)) {
                val m = missing(c.vault, n)
                if (m.isNotEmpty()) { blocks.add(RB.H("@t_type_head|" + Views.arg(n) + "|" + m.size)); blocks.add(RB.L(m.map { (p, ks) -> RItem(Views.raw(Md.baseName(p)), path = p, sub = Views.raw(ks.joinToString(", "))) })) }
            }
            if (blocks.isEmpty()) blocks.add(RB.L(listOf(RItem("@t_h_ok"))))
            Out.Show(Report("@c_type_check", blocks))
        }
        glob(l, "type_fix", "types", { listOf(Param("confirm", "no", YESNO)) }) { c, a ->
            if (arg(a, "confirm") != "yes") return@glob Out.Fail("@m_confirm")
            val w = ArrayList<Pair<String, String>>()
            for (n in typeNames(c.vault)) {
                val defaults = typeFields(c.vault, n).associate { it.first.lowercase() to it }
                for ((p, ks) in missing(c.vault, n)) {
                    var t = w.firstOrNull { it.first == p }?.second ?: c.vault.text(p) ?: continue
                    for (k in ks) { val d = defaults[k.lowercase()]; t = Props.set(t, k, if (d == null || d.second == null || Fields.show(d.second).isEmpty()) "" else yaml(d.second)) }
                    w.removeAll { it.first == p }; w.add(p to t)
                }
            }
            if (w.isEmpty()) Out.Msg("@m_nothing_changed") else Out.Put(write = w, msg = "@m_props_changed|${w.size}")
        }
    }

    fun add(l: MutableList<Cmd>) {
        viewCmds(l)
        savedCmds(l)
        formulaCmds(l)
        relationCmds(l)
        queryCmds(l)
        fieldCmds(l)
        kanbanCmds(l)
        typeCmds(l)
    }
}
