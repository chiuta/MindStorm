package tf.trom.mindstorm

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import tf.trom.mindstorm.core.vault.Act
import tf.trom.mindstorm.core.vault.Commands
import tf.trom.mindstorm.core.vault.Ctx
import tf.trom.mindstorm.core.vault.DayPlan
import tf.trom.mindstorm.core.vault.Options
import tf.trom.mindstorm.core.vault.Opts
import tf.trom.mindstorm.core.vault.Out
import tf.trom.mindstorm.core.vault.PKind
import tf.trom.mindstorm.core.vault.Periodic
import tf.trom.mindstorm.core.vault.RB
import tf.trom.mindstorm.core.vault.Recur
import tf.trom.mindstorm.core.vault.TaskEdit
import tf.trom.mindstorm.core.vault.TaskParse
import tf.trom.mindstorm.core.vault.TaskQuery
import tf.trom.mindstorm.core.vault.TaskView
import tf.trom.mindstorm.core.vault.Vault

class TaskTest {
    private val today = "2026-12-19"
    private val one = "one #x"   // descrierea păstrează etichetele

    private fun vault(): Vault {
        val v = Vault()
        v.put("A.md", "# A\n\n- [ ] one 📅 2026-12-18 ⏫ #x\n- [x] two ✅ 2026-12-10\n- [ ] three 📅 2026-12-25 🔼\n- [ ] four\n")
        v.put("B.md", "## Sec\n- [ ] five 📅 2026-12-19\n- [-] six\n")
        return v
    }

    private fun ctx(text: String, s: Int = 0, e: Int = s, v: Vault = Vault(), path: String? = "N.md", opts: Options = Options()) =
        Ctx(v, path, text, s, e, today, "09:30", "en", opts)

    private fun edited(o: Out): String { assertTrue("expected Edit, got ${o::class.simpleName}", o is Out.Edit); return (o as Out.Edit).text }

    private fun descs(v: Vault, q: String): List<String> = TaskQuery.run(v, TaskQuery.parse(q, today), today).flatMap { it.second }.map { it.desc }

    @Test fun parseTask() {
        val t = TaskParse.parse("N.md", 3, "  - [ ] Write report #work 📅 2026-12-31 ⏳ 2026-12-28 🛫 2026-12-20 ⏫ 🔁 every week ➕ 2026-12-01 ^abc", "Sec")!!
        assertEquals("  ", t.indent)
        assertEquals(' ', t.status)
        assertEquals("Write report #work", t.desc)
        assertEquals("2026-12-31", t.due)
        assertEquals("2026-12-28", t.scheduled)
        assertEquals("2026-12-20", t.start)
        assertEquals("2026-12-01", t.created)
        assertEquals(1, t.pri)
        assertEquals("every week", t.recur)
        assertEquals(listOf("work"), t.tags)
        assertEquals("Sec", t.heading)
        assertTrue(t.isOpen)

        val d = TaskParse.parse("N.md", 0, "- [x] Pay [due:: 2026-12-05] [completion:: 2026-12-04] [priority:: high]", "")!!
        assertEquals("Pay", d.desc)
        assertEquals("2026-12-05", d.due)
        assertEquals("2026-12-04", d.done)
        assertEquals(1, d.pri)
        assertTrue(d.isDone)

        val i = TaskParse.parse("N.md", 0, "- [/] Build 🆔 a1 ⛔ b2, c3 🔽", "")!!
        assertEquals("a1", i.id)
        assertEquals(listOf("b2", "c3"), i.depends)
        assertEquals(4, i.pri)
        assertEquals("IN_PROGRESS", i.type)
        assertEquals("Build", i.desc)
        assertNull(TaskParse.parse("N.md", 0, "just text", ""))
    }

    @Test fun editFields() {
        assertEquals("- [ ] A 📅 2026-12-20", TaskEdit.setDate("- [ ] A", "due", "2026-12-20"))
        assertEquals("- [ ] A 📅 2026-12-25 ⏫", TaskEdit.setDate("- [ ] A 📅 2026-12-20 ⏫", "due", "2026-12-25"))
        assertEquals("- [ ] A ⏫", TaskEdit.setDate("- [ ] A 📅 2026-12-20 ⏫", "due", null))
        assertEquals("- [ ] A 📅 2026-12-20 ^id1", TaskEdit.setDate("- [ ] A ^id1", "due", "2026-12-20"))
        assertEquals("- [ ] A [due:: 2026-02-02]", TaskEdit.setDate("- [ ] A [due:: 2026-01-01]", "due", "2026-02-02"))
        assertEquals("- [ ] A", TaskEdit.setDate("- [ ] A", "due", null))
        assertEquals("- [ ] A 🔺", TaskEdit.setPriority("- [ ] A", 0))
        assertEquals("- [ ] A ⏬", TaskEdit.setPriority("- [ ] A ⏫", 5))
        assertEquals("- [ ] A", TaskEdit.setPriority("- [ ] A ⏫", 3))
        assertEquals("- [ ] A 🔁 every day", TaskEdit.setRecur("- [ ] A", "every day"))
        assertEquals("- [ ] A 🔁 every week 📅 2026-12-20", TaskEdit.setRecur("- [ ] A 🔁 every day 📅 2026-12-20", "every week"))
        assertEquals("- [ ] A 📅 2026-12-20", TaskEdit.setRecur("- [ ] A 🔁 every day 📅 2026-12-20", null))
        assertEquals("  - [/] A", TaskEdit.setStatus("  - [ ] A", '/'))
    }

    @Test fun recurrence() {
        assertEquals("2026-02-28", Recur.next(Recur.parse("every month")!!, "2026-01-31"))
        assertEquals("2026-12-21", Recur.next(Recur.parse("every weekday")!!, "2026-12-18"))
        assertEquals("2026-12-21", Recur.next(Recur.parse("every week on Monday, Friday")!!, "2026-12-18"))
        assertEquals("2026-12-25", Recur.next(Recur.parse("every week on Monday, Friday")!!, "2026-12-21"))
        assertEquals("2027-01-02", Recur.next(Recur.parse("every 2 weeks")!!, today))
        assertEquals("2027-01-15", Recur.next(Recur.parse("every month on the 15th")!!, today))
        assertEquals("2026-02-28", Recur.next(Recur.parse("every month on the last")!!, "2026-01-15"))
        assertEquals("2027-12-19", Recur.next(Recur.parse("every year")!!, today))
        assertEquals("2026-12-23", Recur.next(Recur.parse("every 4 days")!!, today))
        assertEquals("2026-12-21", Recur.next(Recur.parse("every monday")!!, today))
        assertEquals("2026-12-20", Recur.next(Recur.parse("daily")!!, today))
        assertTrue(Recur.parse("every week when done")!!.whenDone)
        assertNull(Recur.parse("every blue moon"))
        assertNull(Recur.parse("sometimes"))
    }

    @Test fun toggle() {
        assertEquals(listOf("- [x] A ✅ 2026-12-19"), TaskEdit.toggle("- [ ] A", today, true, true))
        assertEquals(listOf("- [x] A"), TaskEdit.toggle("- [ ] A", today, false, true))
        assertEquals(listOf("- [ ] A"), TaskEdit.toggle("- [x] A ✅ 2026-12-19", today, true, true))
        assertEquals(
            listOf("- [x] Water 🔁 every week 📅 2026-12-19 ✅ 2026-12-19", "- [ ] Water 🔁 every week 📅 2026-12-26"),
            TaskEdit.toggle("- [ ] Water 🔁 every week 📅 2026-12-19", today, true, true),
        )
        assertEquals(1, TaskEdit.toggle("- [ ] Water 🔁 every week 📅 2026-12-19", today, true, false).size)
        assertEquals("- [ ] A 🔁 every day 📅 2026-12-20", TaskEdit.toggle("- [ ] A 🔁 every day", today, true, true)[1])
        assertEquals("- [ ] A 🔁 every week when done 📅 2026-12-26", TaskEdit.toggle("- [ ] A 🔁 every week when done 📅 2026-12-01", today, true, true)[1])
        assertEquals(1, TaskEdit.toggle("- [ ] A 🔁 every blue moon", today, true, true).size)
    }

    @Test fun queries() {
        val v = vault()
        assertEquals(listOf(one), descs(v, "not done; due before today"))
        assertEquals(listOf(one), descs(v, "overdue"))
        assertEquals(listOf("five"), descs(v, "due today"))
        assertEquals(listOf(one, "five"), descs(v, "due this week; not done"))
        assertEquals(listOf("four", "six"), descs(v, "no due date; not done"))
        assertEquals(listOf(one), descs(v, "priority is high"))
        assertEquals(listOf(one, "three"), descs(v, "priority above none"))
        assertEquals(listOf("five", "six"), descs(v, "path includes B"))
        assertEquals(listOf(one), descs(v, "tag includes #x"))
        assertEquals(listOf("three"), descs(v, "description includes thr"))
        assertEquals(listOf("five", "six"), descs(v, "heading includes sec"))
        assertEquals(listOf("six"), descs(v, "status.type is CANCELLED"))
        assertEquals(listOf("three"), descs(v, "due after today; not done"))
        assertEquals(listOf(one), descs(v, "due on or before 2026-12-18"))
        assertEquals(listOf(one, "five"), descs(v, "due today OR due before today; not done"))
        assertEquals(listOf(one, "five", "three"), descs(v, "has due date\nnot done\nsort by due"))
        assertEquals(listOf("three", "five", one), descs(v, "has due date; not done; sort by due reverse"))
        assertEquals(listOf(one, "five"), descs(v, "has due date; not done; sort by due; limit 2"))
        assertEquals(listOf(one, "three"), descs(v, "path includes A; not done; has due date"))
        assertEquals(listOf(one, "two", "three", "four", "five", "six"), descs(v, ""))
        assertEquals(listOf("two"), descs(v, "done"))
        assertEquals(listOf("three", "five", one), descs(v, "due in 2026-12-18 2026-12-30; not done; sort by due reverse"))
        assertEquals("frobnicate", TaskQuery.parse("frobnicate", today).error)
        val g = TaskQuery.run(v, TaskQuery.parse("group by path; not done", today), today)
        assertEquals(listOf("A.md", "B.md"), g.map { it.first })
        assertEquals(listOf(3, 2), g.map { it.second.size })   // „six” e anulată, deci nu e „done”
        val pr = TaskQuery.run(v, TaskQuery.parse("not done; group by priority", today), today)
        assertEquals(listOf("high", "medium", "none"), pr.map { it.first })
        val pd = TaskQuery.run(v, TaskQuery.parse("not done; group by due", today), today)
        assertEquals(listOf("2026-12-18", "2026-12-19", "2026-12-25", ""), pd.map { it.first })
    }

    @Test fun agenda() {
        val v = vault()
        val b = TaskView.buckets(v, today)
        assertEquals(listOf("@t_overdue", "@t_today", "@t_tomorrow", "@t_next7", "@t_later", "@t_undated"), b.map { it.first })
        assertEquals(listOf(listOf(one), listOf("five"), emptyList(), listOf("three"), emptyList(), listOf("four")), b.map { x -> x.second.map { it.desc } })
        val r = TaskView.agenda(v, today)
        assertEquals("@c_agenda", r.title)
        assertTrue(r.blocks.any { it is RB.L })
        val board = TaskView.board(v, today)
        assertTrue(board.blocks[0] is RB.Board)
        val q = TaskView.query(v, "not done; sort by due", today, Act("tasks_query"))
        val first = (q.blocks.first { it is RB.L } as RB.L).items[0]
        assertEquals("act_task_toggle", first.act!!.cmd)
        assertEquals("A.md", first.path)
        assertEquals("tasks_query", first.act!!.args["re"])
    }

    @Test fun toggleFromReport() {
        val v = vault()
        val line = "- [ ] three 📅 2026-12-25 🔼"
        val ok = Commands.run("act_task_toggle", ctx("", v = v, path = null), mapOf("path" to "A.md", "line" to "4", "text" to line, "re" to "agenda"))
        assertTrue(ok is Out.Put)
        val put = ok as Out.Put
        assertEquals("A.md", put.write[0].first)
        assertTrue(put.write[0].second.contains("- [x] three 📅 2026-12-25 🔼 ✅ 2026-12-19"))
        assertEquals("agenda", put.then!!.cmd)
        // numărul liniei s-a mutat între timp: se găsește după text
        val moved = Commands.run("act_task_toggle", ctx("", v = v, path = null), mapOf("path" to "A.md", "line" to "9", "text" to line))
        assertTrue(moved is Out.Put)
        assertNull((moved as Out.Put).then)
        assertTrue(Commands.run("act_task_toggle", ctx("", v = v, path = null), mapOf("path" to "A.md", "line" to "4", "text" to "- [ ] nope")) is Out.Fail)
        assertTrue(Commands.available(Options(), false).none { it.id.startsWith("act_") })
    }

    @Test fun taskCommands() {
        val t = "- [ ] A\n- [ ] B\n"
        assertEquals("- [x] A ✅ 2026-12-19\n- [ ] B\n", edited(Commands.run("task_toggle", ctx(t, 2), emptyMap())))
        assertEquals("- [x] A ✅ 2026-12-19\n- [x] B ✅ 2026-12-19\n", edited(Commands.run("task_toggle", ctx(t, 0, t.length), emptyMap())))
        assertEquals("- [ ] plain\n", edited(Commands.run("task_toggle", ctx("plain\n", 2), emptyMap())))
        assertEquals("- [ ] item\n", edited(Commands.run("task_toggle", ctx("- item\n", 2), emptyMap())))
        val noDate = Options().also { it.set("task_done_date", false) }
        assertEquals("- [x] A\n- [ ] B\n", edited(Commands.run("task_toggle", ctx(t, 0, opts = noDate), emptyMap())))
        assertEquals("- [ ] A 📅 2026-12-20\n- [ ] B\n", edited(Commands.run("task_due", ctx(t, 1), mapOf("when" to "tomorrow"))))
        assertEquals("- [ ] A ⏳ 2026-12-26\n- [ ] B\n", edited(Commands.run("task_scheduled", ctx(t, 1), mapOf("when" to "+1w"))))
        assertEquals("- [ ] A\n- [ ] B\n", edited(Commands.run("task_due", ctx("- [ ] A 📅 2026-12-20\n- [ ] B\n", 1), mapOf("when" to ""))))
        assertTrue(Commands.run("task_due", ctx(t, 1), mapOf("when" to "whenever")) is Out.Fail)
        assertEquals("- [ ] A 🔺\n- [ ] B\n", edited(Commands.run("task_priority", ctx(t, 1), mapOf("level" to "highest"))))
        assertEquals("- [ ] A ⏫\n- [ ] B\n", edited(Commands.run("task_priority_up", ctx("- [ ] A 🔼\n- [ ] B\n", 1), emptyMap())))
        assertEquals("- [ ] A 🔁 every week\n- [ ] B\n", edited(Commands.run("task_recur", ctx(t, 1), mapOf("rule" to "every week"))))
        assertTrue(Commands.run("task_recur", ctx(t, 1), mapOf("rule" to "every blue moon")) is Out.Fail)
        assertEquals("- [/] A\n- [ ] B\n", edited(Commands.run("task_status", ctx(t, 1), mapOf("status" to "doing"))))
        assertEquals("- [-] A ❌ 2026-12-19\n- [ ] B\n", edited(Commands.run("task_cancel", ctx(t, 1), emptyMap())))
        assertEquals("- [ ] A\n- [ ] B\n", edited(Commands.run("task_cancel", ctx("- [-] A ❌ 2026-12-19\n- [ ] B\n", 1), emptyMap())))
        assertEquals("- [x] A ✅ 2026-12-19\n- [ ] B\n", edited(Commands.run("task_status", ctx(t, 1), mapOf("status" to "done"))))
        assertTrue(Commands.run("task_due", ctx("no task\n", 1), mapOf("when" to "today")) is Out.Fail)
    }

    @Test fun logseqStyle() {
        assertEquals("- TODO item\n", edited(Commands.run("todo_cycle", ctx("- item\n", 2), mapOf("flow" to "todo"))))
        assertEquals("- DOING item\n", edited(Commands.run("todo_cycle", ctx("- TODO item\n", 2), mapOf("flow" to "todo"))))
        assertEquals("- DONE item\n", edited(Commands.run("todo_cycle", ctx("- DOING item\n", 2), mapOf("flow" to "todo"))))
        assertEquals("- item\n", edited(Commands.run("todo_cycle", ctx("- DONE item\n", 2), mapOf("flow" to "todo"))))
        assertEquals("- LATER item\n", edited(Commands.run("todo_cycle", ctx("- item\n", 2), mapOf("flow" to "later"))))
        assertEquals("- NOW item\n", edited(Commands.run("todo_cycle", ctx("- LATER item\n", 2), mapOf("flow" to "later"))))
        assertEquals("- WAITING item\n", edited(Commands.run("todo_set", ctx("- item\n", 2), mapOf("state" to "WAITING"))))
        assertEquals("item\n", edited(Commands.run("todo_set", ctx("TODO item\n", 2), mapOf("state" to "none"))))
        assertEquals("- TODO [#A] item\n", edited(Commands.run("todo_priority", ctx("- TODO item\n", 2), mapOf("level" to "A"))))
        assertEquals("- TODO [#B] item\n", edited(Commands.run("todo_priority", ctx("- TODO [#A] item\n", 2), mapOf("level" to "B"))))
        assertEquals("- TODO item\n", edited(Commands.run("todo_priority", ctx("- TODO [#A] item\n", 2), mapOf("level" to "none"))))
        assertEquals("- TODO x\n  SCHEDULED: <2026-12-19 Sat>\n", edited(Commands.run("org_scheduled", ctx("- TODO x\n", 2), mapOf("when" to "today"))))
        assertEquals("- TODO x\n  SCHEDULED: <2026-12-20 Sun>\n", edited(Commands.run("org_scheduled", ctx("- TODO x\n  SCHEDULED: <2026-12-19 Sat>\n", 2), mapOf("when" to "tomorrow"))))
        assertEquals("- TODO x\n  DEADLINE: <2026-12-26 Sat>\n", edited(Commands.run("org_deadline", ctx("- TODO x\n", 2), mapOf("when" to "+1w"))))
    }

    @Test fun archiveAndSort() {
        assertEquals("- [ ] b\n\n## Archive\n\n- [x] a\n  - note\n", TaskArchiveTest.run("- [x] a\n  - note\n- [ ] b\n"))
        assertEquals("- [ ] b\n\n## Archive\n\n- [x] old\n- [-] a\n", TaskArchiveTest.run("- [-] a\n- [ ] b\n\n## Archive\n\n- [x] old\n"))
        assertNull(tf.trom.mindstorm.core.vault.CmdTasks.archive("- [ ] only\n"))
        val t = "- [ ] b 📅 2026-12-20\n- [ ] a 📅 2026-12-18\n  - child of a\n- [ ] c\n"
        assertEquals("- [ ] a 📅 2026-12-18\n  - child of a\n- [ ] b 📅 2026-12-20\n- [ ] c\n", edited(Commands.run("tasks_sort", ctx(t, 3), mapOf("by" to "due"))))
        val p = "- [ ] low 🔽\n- [ ] top 🔺\n"
        assertEquals("- [ ] top 🔺\n- [ ] low 🔽\n", edited(Commands.run("tasks_sort", ctx(p, 0, p.length - 1), mapOf("by" to "priority"))))
        assertTrue(Commands.run("tasks_sort", ctx("text\n", 1), mapOf("by" to "due")) is Out.Fail)
    }

    @Test fun dayPlan() {
        assertEquals(Triple(540, 630, "Write"), DayPlan.parse("09:00 - 10:30 Write"))
        assertEquals(Triple(545, -1, "Call"), DayPlan.parse("9:05 Call"))
        assertNull(DayPlan.parse("Call at 9"))
        assertEquals("- [ ] 09:30 - 10:30 Go", DayPlan.shift("- [ ] 09:00 - 10:00 Go", 30))
        assertEquals("- [ ] 23:45 x", DayPlan.shift("- [ ] 00:15 x", -30))
        assertEquals("- [ ] 14:00 - 14:45 ", edited(Commands.run("plan_insert", ctx("", 0), mapOf("start" to "14:00", "minutes" to "45"))))
        assertEquals("- [ ] 09:30 - 10:00 ", edited(Commands.run("plan_insert", ctx("", 0), emptyMap())))
        assertTrue(Commands.run("plan_insert", ctx("", 0), mapOf("start" to "x")) is Out.Fail)
        assertEquals("- [ ] 09:15 A\n- [ ] free\n", edited(Commands.run("plan_shift", ctx("- [ ] 09:00 A\n- [ ] free\n", 0), mapOf("minutes" to "15"))))
        val v = Vault()
        v.put("Daily/2026-12-19.md", "# d\n- [ ] 10:00 - 11:00 B\n- [ ] 09:00 A\n- [ ] free\n")
        val r = DayPlan.view(v, today)
        val items = (r.blocks[1] as RB.L).items.map { it.text }
        assertEquals(listOf("☐ 09:00  A", "☐ 10:00–11:00  B"), items)
        assertEquals(1, ((r.blocks[3]) as RB.L).items.size)
        assertEquals("@c_plan_view", r.title)
    }

    @Test fun periodicNames() {
        assertEquals("Daily/2026-12-19.md", Periodic.path(PKind.DAY, today))
        assertEquals("Weekly/2026-W51.md", Periodic.path(PKind.WEEK, today))
        assertEquals("Monthly/2026-12.md", Periodic.path(PKind.MONTH, today))
        assertEquals("Quarterly/2026-Q4.md", Periodic.path(PKind.QUARTER, today))
        assertEquals("Yearly/2026.md", Periodic.path(PKind.YEAR, today))
        assertEquals(PKind.WEEK to "2026-12-14", Periodic.parse("Weekly/2026-W51.md"))
        assertEquals(PKind.WEEK to "2027-01-04", Periodic.parse("2027-W01.md"))
        assertEquals(PKind.WEEK to "2026-12-28", Periodic.parse("2026-W53.md"))
        assertEquals(PKind.QUARTER to "2026-10-01", Periodic.parse("2026-Q4"))
        assertEquals(PKind.MONTH to "2026-12-01", Periodic.parse("Monthly/2026-12.md"))
        assertEquals(PKind.YEAR to "2026-01-01", Periodic.parse("Yearly/2026.md"))
        assertEquals(PKind.DAY to today, Periodic.parse("Daily/2026-12-19.md"))
        assertNull(Periodic.parse("Notes/x.md"))
        assertNull(Periodic.parse("2026-13.md"))
        assertNull(Periodic.parse("2026-02-30.md"))
        assertEquals("2026-12-20", Periodic.neighbor(PKind.DAY, today, 1))
        assertEquals("2026-12-07", Periodic.neighbor(PKind.WEEK, today, -1))
        assertEquals("2027-01-01", Periodic.neighbor(PKind.MONTH, today, 1))
        assertEquals("2027-01-01", Periodic.neighbor(PKind.QUARTER, today, 1))
        assertEquals("2025-01-01", Periodic.neighbor(PKind.YEAR, today, -1))
        assertEquals("2026-10-01", Periodic.start(PKind.QUARTER, today))
        assertEquals("2026-12-31", Periodic.end(PKind.QUARTER, today))
        assertEquals("2026-12-20", Periodic.end(PKind.WEEK, today))
    }

    @Test fun periodicNotes() {
        val v = Vault()
        val (p, text) = Periodic.ensure(v, PKind.DAY, today, "09:30", "en")
        assertEquals("Daily/2026-12-19.md", p)
        assertTrue(text!!.startsWith("# 2026-12-19\n"))
        v.put(p, text)
        assertNull(Periodic.ensure(v, PKind.DAY, today, "09:30", "en").second)
        val w = Periodic.ensure(v, PKind.WEEK, today, "09:30", "en").second!!
        assertTrue(w.contains("[[2026-W50]] · [[2026-W52]]"))
        assertTrue(w.contains("- [[2026-12-14]]") && w.contains("- [[2026-12-20]]"))
        v.put("Templates/Weekly.md", "# {{title}}\n{{date:YYYY-MM-DD}}\n")
        assertEquals("# 2026-W51\n2026-12-14\n", Periodic.ensure(v, PKind.WEEK, today, "09:30", "en").second)

        val c = ctx("", v = v, path = null)
        val o = Commands.run("daily_open", c, mapOf("when" to "yesterday")) as Out.Put
        assertEquals("Daily/2026-12-18.md", o.open)
        assertEquals("Daily/2026-12-18.md", o.write[0].first)
        val again = Commands.run("daily_open", c, mapOf("when" to "today")) as Out.Put
        assertEquals("Daily/2026-12-19.md", again.open)
        assertTrue(again.write.isEmpty())
        assertEquals("Weekly/2026-W51.md", (Commands.run("weekly_open", c, emptyMap()) as Out.Put).open)
        assertEquals("Yearly/2026.md", (Commands.run("yearly_open", c, emptyMap()) as Out.Put).open)
        assertTrue(Commands.run("daily_open", c, mapOf("when" to "never")) is Out.Fail)

        val n = ctx("", v = v, path = "Daily/2026-12-19.md")
        assertEquals("Daily/2026-12-18.md", (Commands.run("periodic_prev", n, emptyMap()) as Out.Put).open)
        assertEquals("Daily/2026-12-20.md", (Commands.run("periodic_next", n, emptyMap()) as Out.Put).open)
        assertEquals("Weekly/2026-W51.md", (Commands.run("periodic_up", n, emptyMap()) as Out.Put).open)
        assertTrue(Commands.run("periodic_prev", ctx("", v = v, path = "Other.md"), emptyMap()) is Out.Fail)
        assertTrue(Commands.run("periodic_up", ctx("", v = v, path = "Yearly/2026.md"), emptyMap()) is Out.Fail)
    }

    @Test fun calendar() {
        val v = vault()
        v.put("Daily/2026-12-19.md", "# d\n\nhello there\n")
        assertEquals("2027-01-01", Periodic.month("next month", today))
        assertEquals("2026-03-01", Periodic.month("2026-03", today))
        assertEquals("2026-12-01", Periodic.month("", today))
        assertNull(Periodic.month("garbage", today))
        val r = Periodic.calendar(v, "2026-12-01", today)
        val g = r.blocks.filterIsInstance<RB.Grid>()[0]
        assertEquals(7, g.head.size)
        assertEquals(1 + 31, g.cells.size)
        val c19 = g.cells[1 + 18]
        assertEquals("[19]", c19.label)
        assertEquals("Daily/2026-12-19.md", c19.path)
        assertEquals(1, c19.count)
        assertNull(c19.act)
        val c20 = g.cells[1 + 19]
        assertNull(c20.path)
        assertEquals("daily_open", c20.act!!.cmd)
        assertEquals("2026-12-20", c20.act!!.args["when"])
        assertEquals("@t_my|@t_m12|2026", (r.blocks[0] as RB.H).text)
        val out = Commands.run("calendar", ctx("", v = v, path = null), mapOf("month" to "next month"))
        assertTrue(out is Out.Show)
        assertTrue(Commands.run("calendar", ctx("", v = v, path = null), mapOf("month" to "zzz")) is Out.Fail)
    }

    @Test fun journal() {
        val v = Vault()
        v.put("Daily/2025-12-19.md", "# 2025-12-19\n\nlast year\n")
        v.put("Daily/2024-12-19.md", "# 2024-12-19\n\ntwo years ago\n")
        v.put("Daily/2026-12-17.md", "# 2026-12-17\n\nwrote a lot of text here today\n")
        v.put("Daily/2026-12-18.md", "# 2026-12-18\n\nmore text\n")
        v.put("Daily/2026-12-19.md", "# 2026-12-19\n\nand more\n")
        v.put("Daily/2026-12-01.md", "# 2026-12-01\n\n## Tasks\n\n- [ ] \n")
        v.put("Idea.md", "---\ncreated: 2023-12-19\n---\nx")
        val r = Periodic.onThisDay(v, today)
        val items = (r.blocks[1] as RB.L).items
        assertEquals(listOf("2025-12-19", "2024-12-19", "Idea"), items.map { it.text })
        assertEquals("last year", items[0].sub)
        assertEquals(3 to 3, Periodic.streaks(v, today))
        assertEquals(3 to 3, Periodic.streaks(v, "2026-12-20"))   // ieri a scris, azi încă nu: seria continuă
        assertEquals(0 to 3, Periodic.streaks(v, "2026-12-30"))
        val h = Periodic.heatmap(v, today)
        val rows = (h.blocks[0] as RB.Mono).text.split("\n")
        assertEquals(7, rows.size)
        assertTrue(rows.all { it.length == 26 })
        assertEquals("@t_streak|3|3", (h.blocks[1] as RB.H).text)
        val f = Periodic.feed(v, 2)
        assertEquals(listOf("2026-12-19", "2026-12-18"), (f.blocks[0] as RB.L).items.map { it.text })
        assertEquals("and more", (f.blocks[0] as RB.L).items[0].sub)
        assertTrue(Periodic.feed(Vault(), 5).blocks[0] is RB.H)
    }

    @Test fun dateLinks() {
        val t = "see next friday ok"
        assertEquals("see [[2026-12-25|next friday]] ok", edited(Commands.run("date_link", ctx(t, 4, 15), emptyMap())))
        assertEquals("on [[2026-12-31]]", edited(Commands.run("date_link", ctx("on 2026-12-31", 3, 13), emptyMap())))
        assertTrue(Commands.run("date_link", ctx(t, 4), emptyMap()) is Out.Fail)
        assertTrue(Commands.run("date_link", ctx(t, 0, 3), emptyMap()) is Out.Fail)
    }

    @Test fun registry() {
        val ids = Commands.all.map { it.id }
        assertEquals(ids.size, ids.toSet().size)
        for (c in Commands.all) assertNotNull("opțiune lipsă pentru ${c.id}: ${c.opt}", Opts.byId[c.opt])
        val oids = Opts.all.map { it.id }
        assertEquals(oids.size, oids.toSet().size)
        for (o in Opts.all) assertTrue("grupă necunoscută ${o.group}", o.group in Opts.groups)
        val off = Options().also { it.set("task_dates", false) }
        assertFalse(Commands.available(off, true).any { it.id == "task_due" })
        assertTrue(Commands.available(Options(), true).any { it.id == "task_due" })
        assertTrue(Commands.available(Options(), false).none { it.needsNote })
        assertTrue(Commands.all.size > 100)
    }
}

/** Ajutor de test: rulează arhivarea pe un text. */
private object TaskArchiveTest {
    fun run(t: String): String? = tf.trom.mindstorm.core.vault.CmdTasks.archive(t)
}
