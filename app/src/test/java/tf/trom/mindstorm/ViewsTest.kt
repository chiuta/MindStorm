package tf.trom.mindstorm

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import tf.trom.mindstorm.core.vault.Act
import tf.trom.mindstorm.core.vault.Agg
import tf.trom.mindstorm.core.vault.Commands
import tf.trom.mindstorm.core.vault.Ctx
import tf.trom.mindstorm.core.vault.Env
import tf.trom.mindstorm.core.vault.Fields
import tf.trom.mindstorm.core.vault.Formula
import tf.trom.mindstorm.core.vault.FormulaError
import tf.trom.mindstorm.core.vault.Md
import tf.trom.mindstorm.core.vault.Options
import tf.trom.mindstorm.core.vault.Opts
import tf.trom.mindstorm.core.vault.Out
import tf.trom.mindstorm.core.vault.RB
import tf.trom.mindstorm.core.vault.Report
import tf.trom.mindstorm.core.vault.Vault
import tf.trom.mindstorm.core.vault.Views

class ViewsTest {
    private val today = "2026-12-19"

    private fun vault(): Vault {
        val v = Vault()
        v.put("Projects/Alpha.md", "---\ntags: [project]\nstatus: doing\ncost: 100\nstart: 2026-01-10\nend: 2026-03-05\ndue: 2026-12-24\nclient: \"[[Acme]]\"\n---\n# Alpha\n\nFirst paragraph of alpha.\n")
        v.put("Projects/Beta.md", "---\ntags: [project]\nstatus: todo\ncost: 250\nstart: 2026-02-01\nend: 2026-02-20\ndue: 2026-12-19\nclient: [[Acme]]\n---\n# Beta\n")
        v.put("Projects/Gamma.md", "---\ntags: [project]\nstatus: done\ncost: 50.5\nstart: 2026-03-01\ndue: 2026-12-30\nclient: \"[[Zed]]\"\n---\n# Gamma\nrating:: 4\n")
        v.put("Acme.md", "# Acme\n\nsector:: [[Tech]], retail\n")
        v.put("Zed.md", "---\nsize: 5\n---\n# Zed\n")
        v.put("Tasks/T1.md", "---\nproject: \"[[Alpha]]\"\nhours: 3\n---\n# T1\n")
        v.put("Tasks/T2.md", "---\nproject: \"[[Alpha]]\"\nhours: 4.5\n---\n# T2\n")
        return v
    }

    private fun ctx(v: Vault, path: String? = null, text: String? = null, s: Int = 0, e: Int = s) =
        Ctx(v, path, text ?: (path?.let { v.text(it) } ?: ""), s, e, today, "10:30", "en", Options())

    private fun run(v: Vault, id: String, args: Map<String, String> = emptyMap(), path: String? = null, text: String? = null, s: Int = 0, e: Int = s): Out =
        Commands.run(id, ctx(v, path, text, s, e), args)

    private fun apply(v: Vault, o: Out) {
        assertTrue("expected Put, got ${o::class.simpleName} ${(o as? Out.Fail)?.text}", o is Out.Put)
        val p = o as Out.Put
        for ((a, b) in p.rename) v.rename(a, b)
        for ((path, t) in p.write) v.put(path, t)
        for (path in p.delete) v.remove(path)
    }

    private fun report(o: Out): Report { assertTrue("expected Show, got ${o::class.simpleName} ${(o as? Out.Fail)?.text}", o is Out.Show); return (o as Out.Show).report }

    private fun f(src: String, path: String = "Projects/Alpha.md", v: Vault = vault()): Any? {
        val env = Env(v, today); env.path = path
        return Formula.run(src, env)
    }

    private fun table(r: Report): RB.T = r.blocks.filterIsInstance<RB.T>().first()

    // ------------------------------------------------------------------ câmpuri

    @Test fun fields() {
        val v = vault()
        val acme = Fields.all(v, "Acme.md")
        assertEquals(listOf<Any?>("[[Tech]]", "retail"), acme["sector"])
        assertEquals(4.0, Fields.get(v, "Projects/Gamma.md", "rating"))
        assertEquals("doing", Fields.get(v, "Projects/Alpha.md", "STATUS"))
        assertEquals("Alpha", Fields.get(v, "Projects/Alpha.md", "file.name"))
        assertEquals("Projects", Fields.get(v, "Projects/Alpha.md", "file.folder"))
        assertEquals(listOf("project"), Fields.get(v, "Projects/Alpha.md", "file.tags"))
        assertEquals(listOf("Projects/Alpha.md"), Fields.links(v, Fields.get(v, "Tasks/T1.md", "project"), "Tasks/T1.md"))
        // legătură scrisă fără ghilimele în front matter
        assertEquals("[[Acme]]", v.info("Projects/Beta.md")!!.props["client"])
        assertEquals(listOf("Acme.md"), Fields.links(v, Fields.get(v, "Projects/Beta.md", "client"), "Projects/Beta.md"))
        assertEquals(listOf("Acme.md"), Fields.links(v, Fields.get(v, "Projects/Alpha.md", "client"), "Projects/Alpha.md"))
        assertEquals("Acme", Fields.show("[[Acme]]"))
        assertEquals("Acme", Fields.show("[[x/Acme|Acme]]"))
        assertEquals("a, b", Fields.show(listOf("a", "b")))
        assertEquals("3", Fields.show(3.0))
        assertEquals("3.5", Fields.show(3.5))
        // câmpuri între paranteze și blocate în cod
        v.put("X.md", "# X\n\nText [mood:: good] and (energy:: 7) here\n\n```\nfake:: no\n```\n- priority:: high\n")
        val x = Fields.all(v, "X.md")
        assertEquals("good", x["mood"]); assertEquals(7.0, x["energy"]); assertEquals("high", x["priority"]); assertFalse(x.containsKey("fake"))
        // front matter are prioritate
        v.put("Y.md", "---\nmood: calm\n---\nmood:: loud\n")
        assertEquals("calm", Fields.all(v, "Y.md")["mood"])
    }

    // ------------------------------------------------------------------ formule

    @Test fun formulaBasics() {
        assertEquals(7.0, f("1 + 2 * 3"))
        assertEquals(9.0, f("(1 + 2) * 3"))
        assertEquals(512.0, f("2 ^ 3 ^ 2"))
        assertEquals(-4.0, f("-2 ^ 2"))
        assertEquals(1.0, f("7 % 3"))
        assertEquals(2.0, f("-1 % 3"))
        assertNull(f("1 / 0"))
        assertEquals("ab", f("\"a\" + 'b'"))
        assertEquals("n=5", f("\"n=\" + 5"))
        assertEquals(8.0, f("\"5\" + 3"))
        assertEquals(200.0, f("cost * 2"))
        assertEquals(100.0, f("cost + nothing"))
        assertNull(f("nothing + nothing"))
        assertEquals(true, f("status == \"DOING\""))
        assertEquals(true, f("status = 'doing' and cost >= 100"))
        assertEquals(false, f("status != \"doing\" or not (cost > 50)"))
        assertEquals("big", f("if(cost > 99, \"big\", \"small\")"))
        assertEquals("small", f("if(cost > 999, \"big\", \"small\")"))
        assertEquals("x", f("coalesce(nothing, \"\", \"x\")"))
        assertEquals(true, f("empty(nothing)"))
        assertEquals(false, f("empty(status)"))
        assertEquals(2.0, f("{cost} / 50"))
        assertEquals("number", f("type(5)")); assertEquals("date", f("type(\"2026-01-01\")")); assertEquals("list", f("type([1])")); assertEquals("empty", f("type(nothing)"))
    }

    @Test fun formulaFunctions() {
        assertEquals(5.0, f("length(\"héllo\")"))
        assertEquals("ABC", f("upper(\"abc\")"))
        assertEquals("a+b", f("replace(\"a-b\", \"-\", \"+\")"))
        assertEquals("el", f("substring(\"hello\", 1, 3)"))
        assertEquals("a+b", f("join([\"a\", \"b\"], \"+\")"))
        assertEquals(6.0, f("sum([1, 2, 3])"))
        assertEquals(2.0, f("avg(1, 2, 3)"))
        assertEquals(3.0, f("max(1, 3, 2)"))
        assertEquals(1.0, f("min([3, 1, 2])"))
        assertEquals(2.57, f("round(2.567, 2)"))
        assertEquals(3.0, f("round(2.5)"))
        assertEquals(2.0, f("floor(2.9)")); assertEquals(3.0, f("ceil(2.1)")); assertEquals(3.0, f("abs(-3)")); assertEquals(4.0, f("sqrt(16)"))
        assertEquals("3.14", f("format(3.14159, 2)"))
        assertEquals("007", f("padStart(\"7\", 3, \"0\")"))
        assertEquals(listOf<Any?>("a", "b"), f("sort([\"b\", \"a\"])"))
        assertEquals(2, (f("unique([1, 1, 2])") as List<*>).size)
        assertEquals("b", f("last([\"a\", \"b\"])")); assertEquals("a", f("first([\"a\", \"b\"])")); assertEquals("b", f("at([\"a\", \"b\"], -1)"))
        assertEquals(true, f("contains([\"a\", \"b\"], \"B\")")); assertEquals(true, f("contains(\"Hello\", \"ell\")"))
        assertEquals(true, f("test(\"abc123\", \"[0-9]+\")"))
        assertEquals("abc#", f("regexReplace(\"abc123\", \"[0-9]+\", \"#\")"))
        assertEquals(listOf<Any?>("a", "b"), f("split(\"a,b\", \",\")"))
        assertEquals("Hello", f("capitalize(\"hello\")"))
        assertEquals(true, f("contains(file.tags, \"project\")"))
        assertEquals("[[Zed]]", f("link(\"Zed\")"))
    }

    @Test fun formulaDates() {
        assertEquals(5.0, f("dateBetween(due, today(), \"days\")"))
        assertEquals(5.0, f("due - today()"))
        assertEquals("2026-12-22", f("today() + 3"))
        assertEquals("2026-12-16", f("today() - 3"))
        assertEquals("2026-02-28", f("dateAdd(\"2026-01-31\", 1, \"month\")"))
        assertEquals("2027-12-19", f("dateAdd(today(), 1, \"year\")"))
        assertEquals("2026-12-26", f("dateAdd(today(), 1, \"week\")"))
        assertEquals(2026.0, f("year(due)")); assertEquals(12.0, f("month(due)")); assertEquals(24.0, f("day(due)"))
        assertEquals(4.0, f("weekday(due)")) // 24 dec 2026 e joi
        assertEquals(4.0, f("quarter(due)"))
        assertEquals(11.0, f("dateBetween(\"2026-12-19\", \"2026-01-19\", \"months\")"))
        assertEquals(1.0, f("dateBetween(\"2027-01-19\", \"2026-01-19\", \"years\")"))
        assertEquals("2026-12-21", f("startOf(\"2026-12-24\", \"week\")"))
        assertEquals("2026-12-31", f("endOf(today(), \"month\")"))
        assertEquals("2026/12/24", f("formatDate(due, \"YYYY/MM/DD\")"))
        assertEquals(true, f("due > today()"))
        assertEquals("2026-12-20", f("date(\"tomorrow\")"))
        assertNull(f("date(\"not a date\")"))
    }

    @Test fun formulaRelations() {
        val v = vault()
        assertEquals(listOf<Any?>("Acme"), f("rel(\"client\")", "Projects/Alpha.md", v))
        assertEquals(5.0, f("rollup(\"client\", \"size\", \"sum\")", "Projects/Gamma.md", v))
        assertEquals(0.0, f("rollup(\"client\", \"size\", \"sum\")", "Projects/Alpha.md", v))
        assertEquals(7.5, f("rollup(\"<project\", \"hours\", \"sum\")", "Projects/Alpha.md", v))
        assertEquals(2.0, f("rollup(\"<project\", \"hours\", \"count\")", "Projects/Alpha.md", v))
        assertEquals(3.75, f("rollup(\"<project\", \"hours\", \"avg\")", "Projects/Alpha.md", v))
        assertEquals(listOf<Any?>("T1", "T2"), f("reverse_rel(\"project\")", "Projects/Alpha.md", v))
        assertEquals(listOf<Any?>("Alpha"), f("rel(\"project\")", "Tasks/T1.md", v))
    }

    @Test fun formulaErrors() {
        for (bad in listOf("1 +", "nope(1)", "\"abc", "(1", "1 2", "if(1)", "@")) {
            try { Formula.run(bad, Env(vault(), today)); fail("should fail: $bad") } catch (e: FormulaError) { /* ok */ }
        }
        try { Formula.parse(""); fail() } catch (e: FormulaError) { }
        try { Agg.apply("nope", listOf(1.0)); fail() } catch (e: FormulaError) { }
    }

    @Test fun aggregates() {
        val l = listOf<Any?>(3.0, "5", null, "", 3.0, "2026-01-02", "2026-01-01")
        assertEquals(7.0, Agg.apply("count", l))
        assertEquals(5.0, Agg.apply("filled", l))
        assertEquals(2.0, Agg.apply("empty", l))
        assertEquals(4.0, Agg.apply("unique", l))
        assertEquals(11.0, Agg.apply("sum", l))
        assertEquals(3.0, Agg.apply("median", listOf(1.0, 3.0, 9.0)))
        assertEquals(2.0, Agg.apply("median", listOf(1.0, 3.0)))
        assertEquals(8.0, Agg.apply("range", listOf(1.0, 9.0)))
        assertEquals("2026-01-01", Agg.apply("earliest", l)); assertEquals("2026-01-02", Agg.apply("latest", l))
        assertEquals(3.0, Agg.apply("mode", l))
        assertEquals(50.0, Agg.apply("percent_checked", listOf(true, false)))
        assertEquals(2.0, Agg.apply("checked", listOf(true, "true", false)))
        assertNull(Agg.apply("avg", listOf("x")))
    }

    // ------------------------------------------------------------------ vederi

    private val base = mapOf("scope" to "#project")

    @Test fun tableView() {
        val v = vault()
        val r = report(run(v, "view_table", base + mapOf("cols" to "status, cost, Double = cost * 2", "sort" to "-cost")))
        val t = table(r)
        assertEquals(listOf("@t_col_note", "status", "cost", "Double"), t.cols)
        assertEquals(listOf("Beta", "Alpha", "Gamma"), t.rows.map { it[0] })
        assertEquals(listOf("Beta", "todo", "250", "500"), t.rows[0])
        assertEquals("101", t.rows[2][3])
        assertEquals(listOf("Projects/Beta.md", "Projects/Alpha.md", "Projects/Gamma.md"), t.paths)
        // filtru, limită, sortare după text
        val f1 = table(report(run(v, "view_table", base + mapOf("cols" to "cost", "filter" to "cost > 60", "sort" to "file.name desc"))))
        assertEquals(listOf("Beta", "Alpha"), f1.rows.map { it[0] })
        assertEquals(listOf("Gamma"), table(report(run(v, "view_table", base + mapOf("limit" to "1", "sort" to "cost")))).rows.map { it[0] })
        assertEquals(1, table(report(run(v, "view_table", base + mapOf("limit" to "1")))).rows.size)
        // coloană cu nume explicit file.name nu dublează numele
        assertEquals(listOf("file.name", "status"), table(report(run(v, "view_table", base + mapOf("cols" to "file.name, status")))).cols)
        // formulă fără etichetă
        assertEquals(listOf("@t_col_note", "cost / 10"), table(report(run(v, "view_table", base + mapOf("cols" to "=cost / 10")))).cols)
        // câmp din text
        assertEquals("4", table(report(run(v, "view_table", mapOf("scope" to "Projects", "cols" to "rating", "filter" to "rating > 0")))).rows[0][1])
    }

    @Test fun tableGroupAndSummary() {
        val v = vault()
        val r = report(run(v, "view_table", base + mapOf("cols" to "cost", "group" to "status", "order" to "todo, doing", "summary" to "sum")))
        val heads = r.blocks.filterIsInstance<RB.H>().map { it.text }
        assertEquals(listOf("@t_group_head|todo|1", "@t_group_head|doing|1", "@t_group_head|done|1"), heads)
        val sum = r.blocks.filterIsInstance<RB.L>().last().items
        assertEquals(1, sum.size)
        assertEquals("cost", sum[0].text); assertEquals("@t_op_sum|400.5", sum[0].sub)
        val avg = report(run(v, "view_table", base + mapOf("cols" to "cost, status", "summary" to "avg"))).blocks.filterIsInstance<RB.L>().last().items
        assertEquals(1, avg.size) // status nu e numeric
        val cnt = report(run(v, "view_table", base + mapOf("cols" to "cost, status", "summary" to "count"))).blocks.filterIsInstance<RB.L>().last().items
        assertEquals(2, cnt.size)
        // grupare după listă: nota apare în fiecare grup
        val v2 = Vault(); v2.put("A.md", "---\ntags: [x, y]\n---\n"); v2.put("B.md", "---\ntags: [x]\n---\n")
        val g = report(run(v2, "view_list", mapOf("group" to "tags"))).blocks.filterIsInstance<RB.H>().map { it.text }
        assertEquals(listOf("@t_group_head|x|2", "@t_group_head|y|1"), g)
        // grup gol
        val g2 = report(run(v, "view_list", mapOf("scope" to "Tasks", "group" to "nothing"))).blocks.filterIsInstance<RB.H>().map { it.text }
        assertEquals(listOf("@t_group_head|@t_none|2"), g2)
        // nicio notă
        val e = report(run(v, "view_table", mapOf("scope" to "#nothing")))
        assertEquals("@m_no_notes", (e.blocks[0] as RB.L).items[0].text)
    }

    @Test fun listAndGallery() {
        val v = vault()
        val l = (report(run(v, "view_list", base + mapOf("cols" to "status, Days = due - today()", "sort" to "due"))).blocks[0] as RB.L).items
        assertEquals(listOf("Beta", "Alpha", "Gamma"), l.map { it.text })
        assertEquals("todo · Days: 0", l[0].sub)
        assertEquals("Projects/Beta.md", l[0].path)
        val g = (report(run(v, "view_gallery", base + mapOf("sort" to "file.name"))).blocks[0] as RB.L).items
        assertEquals("First paragraph of alpha.", g[0].sub)
    }

    @Test fun boardView() {
        val v = vault()
        val o = run(v, "view_board", base + mapOf("group" to "status", "order" to "todo, doing, done", "cols" to "cost"))
        val r = report(o)
        assertTrue(r.blocks[0] is RB.L)
        val b = r.blocks.filterIsInstance<RB.Board>().first()
        assertEquals(listOf("todo", "doing", "done"), b.cols.map { it.first })
        val beta = b.cols[0].second[0]
        assertEquals("Beta", beta.text); assertEquals("250", beta.sub)
        assertEquals("doing", beta.act!!.args["value"]) // următoarea coloană
        // atingerea mută cardul
        val moved = run(v, beta.act!!.cmd, beta.act!!.args)
        assertTrue(moved is Out.Put)
        val put = moved as Out.Put
        assertTrue(put.write[0].second.contains("status: doing"))
        assertEquals("view_board", put.then!!.cmd)
        assertEquals("status", put.then!!.args["group"])
        apply(v, moved)
        val again = report(run(v, put.then!!.cmd, put.then!!.args)).blocks.filterIsInstance<RB.Board>().first()
        assertEquals(listOf("doing", "done"), again.cols.map { it.first })
        assertEquals(2, again.cols[0].second.size)
        // ultima coloană revine la prima; fără grupare: eroare
        assertEquals("todo", b.cols[2].second[0].act!!.args["value"])
        assertTrue(run(v, "view_board", base) is Out.Fail)
        // valoarea goală șterge proprietatea
        val rm = run(v, "act_set_prop", mapOf("path" to "Projects/Alpha.md", "key" to "status", "value" to "", "again" to ""))
        assertFalse((rm as Out.Put).write[0].second.contains("status:"))
        assertNull(rm.then)
    }

    @Test fun calendarView() {
        val v = vault()
        v.put("Projects/Delta.md", "---\ntags: [project]\ndue: 2026-12-24\n---\n")
        val r = report(run(v, "view_calendar", base + mapOf("date" to "due", "month" to "2026-12")))
        assertEquals("@t_my|@t_m12|2026", (r.blocks[0] as RB.H).text)
        val g = r.blocks[1] as RB.Grid
        assertEquals(7, g.head.size)
        val cells = g.cells.filter { it.label.isNotEmpty() }
        assertEquals(31, cells.size)
        val c19 = cells.first { it.label == "[19]" }
        assertEquals("Projects/Beta.md", c19.path); assertEquals(1, c19.count)
        val c24 = cells.first { it.label == "24" }
        assertNull(c24.path); assertEquals(2, c24.count)
        assertEquals("act_view_day", c24.act!!.cmd)
        val day = report(run(v, c24.act!!.cmd, c24.act!!.args))
        assertEquals(2, (day.blocks[1] as RB.L).items.size)
        assertEquals(3 + 1, r.blocks.filterIsInstance<RB.L>().last().items.size)
        val nav = (r.blocks[2] as RB.L).items
        assertEquals("2026-11", nav[0].act!!.args["month"]); assertEquals("2027-01", nav[1].act!!.args["month"])
        // primul rând începe în ziua săptămânii potrivite: 1 dec 2026 e marți
        assertEquals(1, g.cells.takeWhile { it.label.isEmpty() }.size)
    }

    @Test fun timelineView() {
        val v = vault()
        val r = report(run(v, "view_timeline", base + mapOf("date" to "start", "end" to "end")))
        val m = (r.blocks[0] as RB.Mono).text
        val lines = m.split("\n")
        assertTrue(lines[0].contains("2026-01-10") && lines[0].contains("2026-03-05"))
        assertTrue(lines.any { it.startsWith("Alpha") && it.contains("█") })
        assertTrue(lines.size >= 4)
        val items = (r.blocks[1] as RB.L).items
        assertEquals("Alpha", items[0].text)
        assertEquals("2026-01-10 → 2026-03-05", items[0].sub)
        assertEquals("2026-03-01", items.first { it.text == "Gamma" }.sub) // fără sfârșit
    }

    @Test fun chartView() {
        val v = vault()
        val bar = (report(run(v, "view_chart", base + mapOf("group" to "status", "value" to "cost", "op" to "sum", "kind" to "bar"))).blocks[0] as RB.Mono).text
        assertTrue(bar.lines().first().startsWith("todo")); assertTrue(bar.contains("250")); assertTrue(bar.contains("█"))
        val cnt = (report(run(v, "view_chart", base + mapOf("group" to "client"))).blocks[0] as RB.Mono).text
        assertTrue(cnt.contains("Acme") && cnt.contains("2"));
        val pie = (report(run(v, "view_chart", base + mapOf("group" to "status", "kind" to "pie"))).blocks[0] as RB.Mono).text
        assertTrue(pie.contains("33%"))
        val line = (report(run(v, "view_chart", base + mapOf("group" to "=month(due)", "value" to "cost", "op" to "sum", "kind" to "line"))).blocks[0] as RB.Mono).text
        assertTrue(line.lines()[0].all { it in "▁▂▃▄▅▆▇█" })
        assertTrue(run(v, "view_chart", base) is Out.Fail)
    }

    @Test fun pivotView() {
        val v = vault()
        val t = table(report(run(v, "view_pivot", base + mapOf("rows" to "status", "columns" to "client", "value" to "cost", "op" to "sum"))))
        assertEquals(listOf("status", "Acme", "Zed", "@t_col_total"), t.cols)
        val doing = t.rows.first { it[0] == "doing" }
        assertEquals(listOf("doing", "100", "", "100"), doing)
        assertEquals(listOf("Σ", "350", "50.5", "400.5"), t.rows.last())
        val c = table(report(run(v, "view_pivot", base + mapOf("rows" to "client", "columns" to "status"))))
        assertEquals("3", c.rows.last()[c.cols.indexOf("@t_col_total")])
    }

    @Test fun queryView() {
        val v = vault()
        val t = table(report(run(v, "query_run", mapOf("query" to "table file.name, status from #project sort cost desc"))))
        assertEquals(listOf("file.name", "status"), t.cols)
        assertEquals("Beta", t.rows[0][0])
        val l = (report(run(v, "query_run", mapOf("query" to "list from #project where status = \"done\""))).blocks[0] as RB.L).items
        assertEquals(listOf("Gamma"), l.map { it.text })
        assertTrue(run(v, "query_run", mapOf("query" to "nonsense")) is Out.Fail)
        // câmpurile din text se văd în interogări
        val inline = table(report(run(v, "query_run", mapOf("query" to "table rating from \"Projects\" where rating = 4"))))
        assertEquals("Gamma", Md.baseName(inline.paths[0]!!))
        // inserare ca Markdown
        val ins = run(v, "query_insert", mapOf("query" to "list from #project"), path = "Acme.md", text = "# Acme\n", s = 7) as Out.Edit
        assertTrue(ins.text.contains("- [[Alpha]]") && ins.text.contains("- [[Gamma]]"))
    }

    @Test fun badFormulaInView() {
        val v = vault()
        val o = run(v, "view_table", base + mapOf("cols" to "X = nope(1)"))
        assertTrue(o is Out.Fail && (o as Out.Fail).text.startsWith("@m_bad_formula|"))
        val o2 = run(v, "view_table", base + mapOf("filter" to "1 +"))
        assertTrue(o2 is Out.Fail)
        // eroare de evaluare într-o celulă nu oprește vederea
        val ok = table(report(run(v, "view_table", base + mapOf("cols" to "X = regexReplace(status, \"(\", \"\")"))))
        assertEquals("#ERR", ok.rows[0][1])
    }

    // ------------------------------------------------------------------ vederi salvate și instantanee

    @Test fun savedViews() {
        val v = vault()
        val args = base + mapOf("cols" to "status, cost", "sort" to "-cost", "save" to "Cost board")
        val o = run(v, "view_table", args)
        assertTrue(o is Out.Put)
        val put = o as Out.Put
        assertEquals("Views/Cost board.md", put.write[0].first)
        assertEquals("view_table", put.then!!.cmd)
        assertFalse(put.then!!.args.containsKey("save"))
        apply(v, o)
        assertEquals(listOf("Cost board"), Views.names(v))
        val (type, m) = Views.read(v, "cost board")!!
        assertEquals("table", type)
        assertEquals("status, cost", m["cols"]); assertEquals("-cost", m["sort"]); assertEquals("#project", m["scope"])
        val r = table(report(run(v, "view_run", mapOf("name" to "Cost board"))))
        assertEquals(listOf("Beta", "Alpha", "Gamma"), r.rows.map { it[0] })
        assertTrue(run(v, "view_run", mapOf("name" to "nope")) is Out.Fail)
        val lst = (report(run(v, "views_saved")).blocks[0] as RB.L).items
        assertEquals("Cost board", lst[0].text); assertEquals("table", lst[0].sub); assertEquals("view_run", lst[0].act!!.cmd)
        // nota vederii nu se confundă cu o notă obișnuită; ștergere cu confirmare
        assertTrue(run(v, "view_delete", mapOf("name" to "Cost board")) is Out.Fail)
        apply(v, run(v, "view_delete", mapOf("name" to "Cost board", "confirm" to "yes")))
        assertTrue(Views.names(v).isEmpty())
        // valori cu ghilimele și virgule se păstrează
        val o2 = run(v, "view_table", mapOf("cols" to "Z = if(status == \"done\", \"yes\", \"no\"), cost", "save" to "Q"))
        apply(v, o2)
        assertEquals("Z = if(status == \"done\", \"yes\", \"no\"), cost", Views.read(v, "Q")!!.second["cols"])
        // tipuri diferite: calendar și interogare
        apply(v, run(v, "view_calendar", mapOf("date" to "due", "save" to "Cal")))
        assertEquals("calendar", Views.read(v, "Cal")!!.first)
        apply(v, run(v, "query_run", mapOf("query" to "list from #project")).let { Out.Put(write = listOf(Views.path("Qry") to Views.defNote("query", mapOf("query" to "list from #project"), "Qry"))) })
        assertEquals(3, (report(run(v, "view_run", mapOf("name" to "Qry"))).blocks[0] as RB.L).items.size)
    }

    @Test fun snapshots() {
        val v = vault()
        apply(v, run(v, "view_table", base + mapOf("cols" to "status", "sort" to "file.name", "save" to "All")))
        val note = "# Dash\n\nBefore\n\nAfter\n"
        val at = note.indexOf("After")
        val e = run(v, "view_snapshot", mapOf("name" to "All"), path = "Dash.md", text = note, s = at) as Out.Edit
        assertTrue(e.text.contains("%% view:All:start %%\n| @t_col_note | status |"))
        assertTrue(e.text.contains("| [[Alpha]] | doing |"))
        assertTrue(e.text.contains("%% view:All:end %%"))
        assertTrue(e.text.indexOf("Before") < e.text.indexOf("%% view:All:start") && e.text.indexOf("%% view:All:end") < e.text.indexOf("After"))
        v.put("Dash.md", e.text)
        // al doilea snapshot înlocuiește blocul, nu îl dublează
        val again = run(v, "view_snapshot", mapOf("name" to "All"), path = "Dash.md") as Out.Edit
        assertEquals(1, Regex("%% view:All:start %%").findAll(again.text).count())
        // după o schimbare în date, refresh actualizează
        v.put("Projects/Alpha.md", v.text("Projects/Alpha.md")!!.replace("status: doing", "status: paused"))
        val rf = run(v, "view_refresh", path = "Dash.md") as Out.Edit
        assertTrue(rf.text.contains("| [[Alpha]] | paused |")); assertFalse(rf.text.contains("| doing |"))
        // refresh peste tot
        val all = run(v, "view_refresh_all")
        assertTrue(all is Out.Put && (all as Out.Put).write.single().first == "Dash.md")
        assertEquals(rf.text, (all as Out.Put).write.single().second)
        apply(v, all)
        assertTrue(run(v, "view_refresh", path = "Dash.md") is Out.Msg)
        assertTrue(run(v, "view_refresh_all") is Out.Msg)
        assertEquals(listOf("All"), Views.snapshotNames(rf.text))
        assertTrue(run(v, "view_snapshot", mapOf("name" to "zzz"), path = "Dash.md") is Out.Fail)
    }

    // ------------------------------------------------------------------ relații, câmpuri, kanban, tipuri

    @Test fun relations() {
        val v = vault()
        v.put("Tasks/T3.md", "# T3\n")
        val a = run(v, "relation_add", mapOf("key" to "project", "target" to "Alpha"), path = "Tasks/T3.md") as Out.Edit
        assertTrue(a.text.contains("project: [\"[[Alpha]]\"]"))
        v.put("Tasks/T3.md", a.text)
        assertEquals(listOf("Projects/Alpha.md"), Fields.links(v, Fields.get(v, "Tasks/T3.md", "project"), "Tasks/T3.md"))
        assertTrue(run(v, "relation_add", mapOf("key" to "project", "target" to "Alpha"), path = "Tasks/T3.md") is Out.Msg)
        assertTrue(run(v, "relation_add", mapOf("key" to "project", "target" to "Nope"), path = "Tasks/T3.md") is Out.Fail)
        val b = run(v, "relation_add", mapOf("key" to "project", "target" to "[[Beta]]"), path = "Tasks/T3.md") as Out.Edit
        assertTrue(b.text.contains("[[Alpha]]") && b.text.contains("[[Beta]]"))
        v.put("Tasks/T3.md", b.text)
        val r = run(v, "relation_remove", mapOf("key" to "project", "target" to "Alpha"), path = "Tasks/T3.md") as Out.Edit
        assertFalse(r.text.contains("[[Alpha]]")); assertTrue(r.text.contains("[[Beta]]"))
        val r2 = run(v, "relation_remove", mapOf("key" to "project", "target" to "Beta"), path = "Tasks/T3.md", text = r.text) as Out.Edit
        assertFalse(r2.text.contains("project"))
        // două sensuri
        val tw = run(v, "relation_two_way", mapOf("key" to "client", "back" to "projects"))
        apply(v, tw)
        assertEquals(setOf("Projects/Alpha.md", "Projects/Beta.md"), Fields.links(v, Fields.get(v, "Acme.md", "projects"), "Acme.md").toSet())
        assertEquals(listOf("Projects/Gamma.md"), Fields.links(v, Fields.get(v, "Zed.md", "projects"), "Zed.md"))
        assertTrue(run(v, "relation_two_way", mapOf("key" to "client", "back" to "projects")).let { it is Out.Msg })
        // raport: spre și dinspre
        val rep = report(run(v, "relations_report", path = "Projects/Alpha.md"))
        val heads = rep.blocks.filterIsInstance<RB.H>().map { it.text }
        assertTrue(heads.contains("client")); assertTrue(heads.contains("@t_rel_back|project"))
        val back = report(run(v, "relations_report", path = "Acme.md")).blocks.filterIsInstance<RB.H>().map { it.text }
        assertTrue(back.contains("@t_rel_back|client"))
    }

    @Test fun inlineFieldCommands() {
        val v = vault()
        val rep = report(run(v, "fields_report", path = "Projects/Gamma.md"))
        val heads = rep.blocks.filterIsInstance<RB.H>().map { it.text }
        assertEquals(listOf("@t_fields_props", "@t_fields_inline"), heads)
        val t = "---\ntitle: x\n---\n# N\nmood:: good\n- tags:: a, b\nplain\n```\ncode:: no\n```\n"
        v.put("N.md", t)
        val e = run(v, "fields_to_props", path = "N.md") as Out.Edit
        assertTrue(e.text.contains("mood: good")); assertTrue(e.text.contains("tags: [a, b]"))
        assertFalse(e.text.contains("mood::")); assertTrue(e.text.contains("code:: no")); assertTrue(e.text.contains("plain"))
        assertTrue(run(v, "fields_to_props", path = "Zed.md") is Out.Msg)
        val add = run(v, "fields_add", mapOf("key" to "energy", "value" to "7"), path = "N.md", text = "ab", s = 1) as Out.Edit
        assertEquals("aenergy:: 7b", add.text)
    }

    @Test fun kanbanCommands() {
        val v = vault()
        val n = run(v, "kanban_new", mapOf("name" to "Plan", "columns" to "To do, Doing, Done"))
        assertTrue(n is Out.Put && (n as Out.Put).open == "Plan.md")
        apply(v, n)
        assertTrue(v.text("Plan.md")!!.contains("kanban-plugin"))
        assertTrue(run(v, "kanban_new", mapOf("name" to "Plan")) is Out.Msg)
        var t = v.text("Plan.md")!!
        t = (run(v, "kanban_add_card", mapOf("column" to "doing", "card" to "Write tests"), path = "Plan.md") as Out.Edit).text
        t = (run(v, "kanban_add_card", mapOf("column" to "Done", "card" to "Ship"), path = "Plan.md", text = t) as Out.Edit).text
        v.put("Plan.md", t)
        val cols = tf.trom.mindstorm.core.vault.Kanban.parse(t)
        assertEquals(listOf("Write tests"), cols[1].cards); assertEquals(listOf("Ship"), cols[2].cards)
        t = (run(v, "kanban_add_column", mapOf("name" to "Later"), path = "Plan.md") as Out.Edit).text
        assertEquals(4, tf.trom.mindstorm.core.vault.Kanban.parse(t).size)
        assertTrue(run(v, "kanban_add_column", mapOf("name" to "later"), path = "Plan.md", text = t) is Out.Msg)
        v.put("Plan.md", t)
        // vedere cu mutare prin atingere
        val rep = report(run(v, "kanban_view", path = "Plan.md"))
        val b = rep.blocks.filterIsInstance<RB.Board>().first()
        val card = b.cols[1].second[0]
        assertEquals("Write tests", card.text)
        val mv = run(v, card.act!!.cmd, card.act!!.args)
        assertTrue(mv is Out.Put)
        apply(v, mv)
        assertEquals(listOf("Write tests"), tf.trom.mindstorm.core.vault.Kanban.parse(v.text("Plan.md")!!)[2].cards.filter { it == "Write tests" })
        assertEquals("act_kanban_show", (mv as Out.Put).then!!.cmd)
        // arhivare
        val ar = run(v, "kanban_archive", mapOf("column" to "Done"), path = "Plan.md")
        apply(v, ar)
        assertTrue(v.text("Plan archive.md")!!.contains("- [x] Ship (2026-12-19)"))
        assertTrue(tf.trom.mindstorm.core.vault.Kanban.parse(v.text("Plan.md")!!)[2].cards.isEmpty())
        assertTrue(run(v, "kanban_view", path = "Acme.md") is Out.Fail)
    }

    @Test fun types() {
        val v = vault()
        val n = run(v, "type_new", mapOf("name" to "Project", "fields" to "status=todo, due, cost=0"))
        apply(v, n)
        val tp = v.info("Types/Project.md")!!.props
        assertEquals("todo", tp["status"]); assertEquals("", tp["due"]); assertEquals(0.0, tp["cost"])
        assertTrue(run(v, "type_new", mapOf("name" to "project")) is Out.Msg)
        v.put("Notes/N.md", "# N\n")
        val ap = run(v, "type_apply", mapOf("type" to "Project"), path = "Notes/N.md") as Out.Edit
        v.put("Notes/N.md", ap.text)
        val props = v.info("Notes/N.md")!!.props
        assertEquals(listOf("project"), props["tags"]); assertEquals("todo", props["status"]); assertEquals(0.0, props["cost"]); assertTrue(props.containsKey("due"))
        assertTrue(run(v, "type_apply", mapOf("type" to "Project"), path = "Notes/N.md") is Out.Msg)
        assertTrue(run(v, "type_apply", mapOf("type" to "Nope"), path = "Notes/N.md") is Out.Fail)
        // verificare și reparare
        v.put("Projects/Delta.md", "---\ntags: [project]\nstatus: todo\n---\n")
        val chk = report(run(v, "type_check"))
        val items = chk.blocks.filterIsInstance<RB.L>().flatMap { it.items }
        assertEquals(listOf("Delta"), items.map { it.text }); assertEquals("due, cost", items[0].sub)
        assertTrue(run(v, "type_fix") is Out.Fail)
        apply(v, run(v, "type_fix", mapOf("confirm" to "yes")))
        val d = v.info("Projects/Delta.md")!!.props
        assertEquals(0.0, d["cost"]); assertEquals("", d["due"])
        val ok = report(run(v, "type_check")).blocks.filterIsInstance<RB.L>().flatMap { it.items }.map { it.text }
        assertEquals(listOf("@t_h_ok"), ok)
    }

    @Test fun calcCommands() {
        val v = vault()
        val m = run(v, "calc", mapOf("expr" to "cost * 2 + 1"), path = "Projects/Alpha.md") as Out.Msg
        assertEquals("201", m.text)
        assertEquals("∅", (run(v, "calc", mapOf("expr" to "nothing")) as Out.Msg).text)
        assertTrue(run(v, "calc", mapOf("expr" to "1 +")) is Out.Fail)
        assertTrue(run(v, "calc", mapOf("expr" to "")) is Out.Fail)
        val e = run(v, "calc_insert", mapOf("expr" to "2 + 2"), path = "Acme.md", text = "x = 2 + 2 ok", s = 4, e = 9) as Out.Edit
        assertEquals("x = 4 ok", e.text); assertEquals(5, e.s)
        // selecția e expresia implicită
        val cmd = Commands.find("calc_insert")!!
        assertEquals("2 + 2", cmd.params(ctx(v, "Acme.md", "x = 2 + 2 ok", 4, 9))[0].def)
        val h = report(run(v, "formula_help"))
        assertTrue(h.blocks.filterIsInstance<RB.H>().size >= 8)
    }

    @Test fun registry() {
        val ids = Commands.all.map { it.id }
        assertEquals(ids.size, ids.toSet().size)
        for (g in Opts.all.filter { it.group == "views" }) assertTrue("no command for ${g.id}", Commands.all.any { it.opt == g.id })
        for (c in Commands.all) assertNotNull("option of ${c.id}", Opts.byId[c.opt])
        val off = Options(Opts.all.filter { it.group == "views" }.associate { it.id to false })
        assertTrue(Commands.available(off, true).none { it.opt.startsWith("view_") || it.opt in setOf("formulas", "relations", "query", "inline_fields", "kanban_cmds", "types") })
        assertTrue(Commands.available(Options(), true).none { it.id.startsWith("act_") })
        assertTrue(Commands.available(Options(), false).none { it.needsNote })
        assertEquals(15, Opts.all.count { it.group == "views" })
        // fiecare comandă din vederi are parametri fără cheie dublă
        for (c in Commands.all) { val ks = c.params(ctx(vault(), "Acme.md")).map { it.key }; assertEquals(c.id, ks.size, ks.toSet().size) }
    }
}
