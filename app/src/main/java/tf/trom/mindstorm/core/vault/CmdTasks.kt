package tf.trom.mindstorm.core.vault

/** Comenzile pentru sarcini: bifare, date, priorități, repetare, stări, interogări, agendă, planul zilei, arhivare, sortare. */
object CmdTasks {
    private val noParams: (Ctx) -> List<Param> = { emptyList() }
    private val listItem = Regex("""^(\s*)([-*+]|\d+[.)])\s+(.*)$""")
    private val statusChars = linkedMapOf("todo" to ' ', "doing" to '/', "done" to 'x', "cancelled" to '-', "deferred" to '>', "scheduled" to '<', "question" to '?', "important" to '!', "star" to '*')

    private fun note(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, true, params, run)) }
    private fun glob(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, false, params, run)) }

    /** Indicii primei și ultimei linii atinse de selecție. */
    private fun lineRange(c: Ctx): Pair<Int, Int> {
        val a = LineOps.lineAt(c.text, c.s)
        var b = LineOps.lineAt(c.text, c.e)
        if (c.e > c.s && b > a && c.text[c.e - 1] == '\n') b -= 1
        return a to b
    }

    private fun indentOf(l: String): Int { var n = 0; for (ch in l) { if (ch == ' ') n++ else if (ch == '\t') n += 4 else break }; return n }

    /** Face din linie o sarcină (`- [ ] text`), dacă nu e deja. */
    fun makeTask(l: String): String {
        if (TaskParse.isTask(l)) return l
        if (l.isBlank()) return l
        val m = listItem.matchEntire(l)
        if (m != null) return m.groupValues[1] + m.groupValues[2] + " [ ] " + m.groupValues[3]
        val ind = l.takeWhile { it == ' ' || it == '\t' }
        return ind + "- [ ] " + l.substring(ind.length)
    }

    /** Aplică [f] pe fiecare linie din selecție (sarcină sau nu); [f] întoarce liniile care o înlocuiesc. */
    private fun mapLines(c: Ctx, onlyTasks: Boolean, f: (String) -> List<String>): Out {
        val lines = c.text.split("\n")
        val (a, b) = lineRange(c)
        val out = ArrayList<String>()
        var changed = false
        for (j in lines.indices) {
            val l = lines[j]
            if (j in a..b && (!onlyTasks || TaskParse.isTask(l)) && l.isNotBlank()) {
                val r = f(l)
                if (r.size != 1 || r[0] != l) changed = true
                out.addAll(r)
            } else out.add(l)
        }
        if (!changed) return Out.Fail("@m_not_task")
        val text = out.joinToString("\n")
        val col = c.s - Fmt.lineStart(c.text, c.s)
        val ls = LineOps.offsetOf(text, a)
        val firstLen = out.getOrNull(a)?.length ?: 0
        val pos = ls + minOf(col, firstLen)
        return Out.Edit(text, pos, pos)
    }

    /** Data dintr-un parametru: "" = fără dată (șterge), null = nu am înțeles. */
    private fun dateArg(c: Ctx, a: Map<String, String>, def: String): String? {
        val p = (a["when"] ?: def).trim()
        if (p.isEmpty()) return ""
        if (DateX.parse(p) != null) return p
        return DateX.natural(p, c.today)
    }

    private fun setField(l: MutableList<Cmd>, id: String, opt: String, field: String) {
        note(l, id, opt, { listOf(Param("when", "today")) }) { c, a ->
            val d = dateArg(c, a, "today") ?: return@note Out.Fail("@m_bad_date")
            mapLines(c, true) { listOf(TaskEdit.setDate(it, field, if (d.isEmpty()) null else d)) }
        }
    }

    private fun priOf(name: String): Int = TaskParse.priNames.indexOf(name.lowercase()).let { if (it < 0) 3 else it }

    private val logseqRe = Regex("""^(\s*(?:[-*+]\s+)?)(TODO|DOING|DONE|LATER|NOW|WAITING|CANCELED|CANCELLED|IN-PROGRESS)\s+(.*)$""")
    private val logseqPri = Regex("""\[#[ABC]]\s*""")

    private fun logseqSet(line: String, state: String): String {
        val m = logseqRe.matchEntire(line)
        if (m != null) return m.groupValues[1] + (if (state.isEmpty()) "" else "$state ") + m.groupValues[3]
        val b = Regex("""^(\s*[-*+]\s+)(.*)$""").matchEntire(line)
        if (state.isEmpty()) return line
        return if (b != null) b.groupValues[1] + "$state " + b.groupValues[2] else "- $state " + line.trimStart()
    }

    private fun logseqNext(line: String, flow: String): String {
        val cur = logseqRe.matchEntire(line)?.groupValues?.get(2) ?: ""
        val next = when (cur) {
            "TODO" -> "DOING"; "DOING", "IN-PROGRESS" -> "DONE"; "LATER" -> "NOW"; "NOW" -> "DONE"; "" -> if (flow == "later") "LATER" else "TODO"
            else -> ""
        }
        return logseqSet(line, next)
    }

    private fun orgDate(date: String): String = "<" + date + " " + DateX.weekdayName(DateX.weekday(date), "en").take(3) + ">"

    private fun orgLine(c: Ctx, kind: String, date: String?): Out {
        val lines = c.text.split("\n").toMutableList()
        val i = LineOps.lineAt(c.text, c.s)
        val ind = lines[i].takeWhile { it == ' ' || it == '\t' }
        val pad = ind + (if (Regex("""^\s*[-*+]\s""").containsMatchIn(lines[i])) "  " else "")
        val re = Regex("""^\s*$kind:\s*<.*>\s*$""")
        val has = lines.getOrNull(i + 1)?.let { re.matches(it) } == true
        if (date == null) { if (has) lines.removeAt(i + 1) else return Out.Fail("@m_not_task") }
        else if (has) lines[i + 1] = pad + kind + ": " + orgDate(date)
        else lines.add(i + 1, pad + kind + ": " + orgDate(date))
        val text = lines.joinToString("\n")
        val pos = LineOps.offsetOf(text, i) + minOf(c.s - Fmt.lineStart(c.text, c.s), lines[i].length)
        return Out.Edit(text, pos, pos)
    }

    /** Muta sarcinile terminate (și copiii lor indentați) în secțiunea `## Archive` de la sfârșit. */
    fun archive(text: String): String? {
        val lines = text.split("\n")
        val arch = lines.indexOfFirst { it.trim().equals("## Archive", true) }
        val limit = if (arch >= 0) arch else lines.size
        val moved = ArrayList<String>()
        val keep = ArrayList<String>()
        var i = 0
        while (i < lines.size) {
            val l = lines[i]
            val t = if (i < limit) TaskParse.parse("", 0, l, "") else null
            if (t != null && !t.isOpen) {
                val ind = indentOf(l)
                moved.add(l); i++
                while (i < limit && lines[i].isNotBlank() && indentOf(lines[i]) > ind) { moved.add(lines[i]); i++ }
            } else { keep.add(l); i++ }
        }
        if (moved.isEmpty()) return null
        while (keep.isNotEmpty() && keep.last().isBlank()) keep.removeAt(keep.size - 1)
        if (arch < 0) { keep.add(""); keep.add("## Archive"); keep.add("") }
        keep.addAll(moved)
        return keep.joinToString("\n") + "\n"
    }

    /** Sortează blocurile de sarcini (linie + copii mai indentați) din [a]..[b] după [by]. */
    fun sortBlock(lines: List<String>, a: Int, b: Int, by: String): List<String> {
        val blocks = ArrayList<MutableList<String>>()
        var j = a
        while (j <= b) {
            val blk = arrayListOf(lines[j])
            val ind = indentOf(lines[j])
            j++
            while (j <= b && lines[j].isNotBlank() && indentOf(lines[j]) > ind) { blk.add(lines[j]); j++ }
            blocks.add(blk)
        }
        fun key(blk: List<String>): String {
            val t = TaskParse.parse("", 0, blk[0], "") ?: return "~"
            return TaskQuery.key(t, by)
        }
        val sorted = blocks.sortedBy { key(it) }
        val out = ArrayList<String>(lines.subList(0, a))
        for (blk in sorted) out.addAll(blk)
        out.addAll(lines.subList(b + 1, lines.size))
        return out
    }

    fun add(l: MutableList<Cmd>) {
        // --- bifare și stări
        note(l, "task_toggle", "task_toggle", noParams) { c, _ ->
            val done = c.opts.on("task_done_date")
            val rec = c.opts.on("task_recur")
            mapLines(c, false) { line -> if (TaskParse.isTask(line)) TaskEdit.toggle(line, c.today, done, rec) else listOf(makeTask(line)) }
        }
        note(l, "task_status", "task_states", { listOf(Param("status", "doing", statusChars.keys.toList())) }) { c, a ->
            val ch = statusChars[a["status"] ?: "doing"] ?: '/'
            val done = c.opts.on("task_done_date")
            mapLines(c, false) { line0 ->
                var line = TaskEdit.setStatus(makeTask(line0), ch)
                line = TaskEdit.setDate(line, "cancelled", if (ch == '-') c.today else null)
                if (done) line = TaskEdit.setDate(line, "done", if (ch == 'x') c.today else null)
                listOf(line)
            }
        }
        note(l, "task_cancel", "task_states", noParams) { c, _ ->
            mapLines(c, true) { line ->
                val t = TaskParse.parse("", 0, line, "")!!
                if (t.isCancelled) listOf(TaskEdit.setDate(TaskEdit.setStatus(line, ' '), "cancelled", null))
                else listOf(TaskEdit.setDate(TaskEdit.setDate(TaskEdit.setStatus(line, '-'), "done", null), "cancelled", c.today))
            }
        }

        // --- date
        setField(l, "task_due", "task_dates", "due")
        setField(l, "task_scheduled", "task_dates", "scheduled")
        setField(l, "task_start", "task_dates", "start")
        note(l, "task_created", "task_dates", noParams) { c, _ -> mapLines(c, true) { listOf(TaskEdit.setDate(it, "created", c.today)) } }

        // --- priorități și repetare
        note(l, "task_priority", "task_priority", { listOf(Param("level", "high", TaskParse.priNames)) }) { c, a ->
            val p = priOf(a["level"] ?: "high")
            mapLines(c, true) { listOf(TaskEdit.setPriority(it, p)) }
        }
        note(l, "task_priority_up", "task_priority", noParams) { c, _ ->
            mapLines(c, true) { line -> val t = TaskParse.parse("", 0, line, "")!!; listOf(TaskEdit.setPriority(line, maxOf(0, t.pri - 1))) }
        }
        note(l, "task_priority_down", "task_priority", noParams) { c, _ ->
            mapLines(c, true) { line -> val t = TaskParse.parse("", 0, line, "")!!; listOf(TaskEdit.setPriority(line, minOf(5, t.pri + 1))) }
        }
        note(l, "task_recur", "task_recur", { listOf(Param("rule", "every week")) }) { c, a ->
            val r = (a["rule"] ?: "").trim()
            if (r.isNotEmpty() && Recur.parse(r) == null) return@note Out.Fail("@m_bad_rule")
            mapLines(c, true) { listOf(TaskEdit.setRecur(it, if (r.isEmpty()) null else r)) }
        }

        // --- stiluri Logseq / Org
        note(l, "todo_cycle", "task_logseq", { listOf(Param("flow", "todo", listOf("todo", "later"))) }) { c, a ->
            val flow = a["flow"] ?: "todo"
            mapLines(c, false) { listOf(logseqNext(it, flow)) }
        }
        note(l, "todo_set", "task_logseq", { listOf(Param("state", "TODO", listOf("TODO", "DOING", "DONE", "LATER", "NOW", "WAITING", "CANCELED", "none"))) }) { c, a ->
            val s = a["state"] ?: "TODO"
            mapLines(c, false) { listOf(logseqSet(it, if (s == "none") "" else s)) }
        }
        note(l, "todo_priority", "task_logseq", { listOf(Param("level", "A", listOf("A", "B", "C", "none"))) }) { c, a ->
            val lv = a["level"] ?: "A"
            mapLines(c, false) { line ->
                val m = logseqRe.matchEntire(line)
                val base = if (m != null) m.groupValues[1] + m.groupValues[2] + " " + logseqPri.replace(m.groupValues[3], "") else logseqPri.replace(line, "")
                if (lv == "none") listOf(base)
                else if (m != null) listOf(m.groupValues[1] + m.groupValues[2] + " [#$lv] " + logseqPri.replace(m.groupValues[3], ""))
                else { val b = Regex("""^(\s*[-*+]\s+)(.*)$""").matchEntire(base); listOf(if (b != null) b.groupValues[1] + "[#$lv] " + b.groupValues[2] else "[#$lv] $base") }
            }
        }
        note(l, "org_scheduled", "task_logseq", { listOf(Param("when", "today")) }) { c, a ->
            val d = dateArg(c, a, "today") ?: return@note Out.Fail("@m_bad_date")
            orgLine(c, "SCHEDULED", if (d.isEmpty()) null else d)
        }
        note(l, "org_deadline", "task_logseq", { listOf(Param("when", "today")) }) { c, a ->
            val d = dateArg(c, a, "today") ?: return@note Out.Fail("@m_bad_date")
            orgLine(c, "DEADLINE", if (d.isEmpty()) null else d)
        }

        // --- interogări și agendă
        glob(l, "tasks_query", "task_query", { listOf(Param("q", "not done; due before tomorrow; sort by due")) }) { c, a ->
            val q = a["q"] ?: ""
            Out.Show(TaskView.query(c.vault, q, c.today, Act("tasks_query", mapOf("q" to q))))
        }
        glob(l, "tasks_overdue", "agenda", noParams) { c, _ ->
            val q = "not done; overdue; sort by due"
            Out.Show(TaskView.query(c.vault, q, c.today, Act("tasks_overdue")).copy(title = "@c_tasks_overdue"))
        }
        glob(l, "tasks_today", "agenda", noParams) { c, _ ->
            val q = "not done; due on or before today; sort by due"
            Out.Show(TaskView.query(c.vault, q, c.today, Act("tasks_today")).copy(title = "@c_tasks_today"))
        }
        glob(l, "tasks_week", "agenda", noParams) { c, _ ->
            val q = "not done; due this week; sort by due; sort by priority"
            Out.Show(TaskView.query(c.vault, q, c.today, Act("tasks_week")).copy(title = "@c_tasks_week"))
        }
        glob(l, "agenda", "agenda", noParams) { c, _ -> Out.Show(TaskView.agenda(c.vault, c.today)) }
        glob(l, "agenda_board", "agenda", noParams) { c, _ -> Out.Show(TaskView.board(c.vault, c.today)) }

        // --- planul zilei
        glob(l, "plan_view", "day_planner", { listOf(Param("when", "today")) }) { c, a ->
            val d = dateArg(c, a, "today")
            if (d == null || d.isEmpty()) Out.Fail("@m_bad_date") else Out.Show(DayPlan.view(c.vault, d))
        }
        note(l, "plan_insert", "day_planner", { c -> listOf(Param("start", c.time), Param("minutes", "30")) }) { c, a ->
            val st = Regex("""^(\d{1,2}):(\d{2})$""").matchEntire((a["start"] ?: c.time).trim()) ?: return@note Out.Fail("@m_bad_time")
            val a0 = DayPlan.minutes(st.groupValues[1], st.groupValues[2])
            val len = (a["minutes"] ?: "30").toIntOrNull() ?: 30
            val ins = "- [ ] " + DayPlan.fmt(a0) + " - " + DayPlan.fmt(a0 + len) + " "
            val ls = Fmt.lineStart(c.text, c.s)
            val le = Fmt.lineEnd(c.text, c.s)
            val cur = c.text.substring(ls, le)
            if (cur.isBlank()) { val t = c.text.substring(0, ls) + ins + c.text.substring(le); Out.Edit(t, ls + ins.length, ls + ins.length) }
            else { val t = c.text.substring(0, le) + "\n" + ins + c.text.substring(le); Out.Edit(t, le + 1 + ins.length, le + 1 + ins.length) }
        }
        note(l, "plan_shift", "day_planner", { listOf(Param("minutes", "15")) }) { c, a ->
            val d = (a["minutes"] ?: "15").trim().toIntOrNull() ?: return@note Out.Fail("@m_bad_time")
            val lines = c.text.split("\n")
            val (x, y) = if (c.s == c.e) 0 to lines.size - 1 else lineRange(c)
            val out = lines.mapIndexed { i, s -> if (i in x..y) DayPlan.shift(s, d) else s }
            if (out == lines) Out.Fail("@m_not_task") else { val t = out.joinToString("\n"); Out.Edit(t, minOf(c.s, t.length), minOf(c.s, t.length)) }
        }

        // --- arhivare și sortare
        note(l, "tasks_archive", "task_archive", noParams) { c, _ ->
            val t = archive(c.text) ?: return@note Out.Fail("@m_no_done")
            Out.Edit(t, minOf(c.s, t.length), minOf(c.s, t.length))
        }
        note(l, "tasks_sort", "task_sort", { listOf(Param("by", "due", listOf("due", "scheduled", "start", "priority", "status", "description"))) }) { c, a ->
            val lines = c.text.split("\n")
            val (x, y) = if (c.s == c.e) {
                val i = LineOps.lineAt(c.text, c.s)
                val base = indentOf(lines[i])
                fun inside(k: Int): Boolean = lines[k].isNotBlank() && indentOf(lines[k]) >= base && (TaskParse.isTask(lines[k]) || indentOf(lines[k]) > base)
                var p = i
                var q = i
                while (p > 0 && inside(p - 1)) p--
                while (q < lines.size - 1 && inside(q + 1)) q++
                while (p < q && !(TaskParse.isTask(lines[p]) && indentOf(lines[p]) == base)) p++
                p to q
            } else lineRange(c)
            if (x >= y || !TaskParse.isTask(lines[x])) return@note Out.Fail("@m_not_task")
            val out = sortBlock(lines, x, y, a["by"] ?: "due")
            if (out == lines) Out.Fail("@m_not_task") else { val t = out.joinToString("\n"); Out.Edit(t, minOf(c.s, t.length), minOf(c.s, t.length)) }
        }

        // --- acțiune internă, din rapoarte: bifează o sarcină după cale și linie
        glob(l, "act_task_toggle", "task_toggle", noParams) { c, a ->
            val path = a["path"] ?: return@glob Out.Fail("@m_task_moved")
            val text = c.vault.text(path) ?: return@glob Out.Fail("@m_task_moved")
            val want = a["text"] ?: ""
            val lines = text.split("\n").toMutableList()
            var i = a["line"]?.toIntOrNull() ?: -1
            if (i !in lines.indices || lines[i] != want) i = lines.indexOf(want)
            if (i < 0) return@glob Out.Fail("@m_task_moved")
            val r = TaskEdit.toggle(lines[i], c.today, c.opts.on("task_done_date"), c.opts.on("task_recur"))
            lines.removeAt(i)
            lines.addAll(i, r)
            val then = a["re"]?.let { cmd -> Act(cmd, a.filterKeys { it.startsWith("re.") }.mapKeys { it.key.substring(3) }) }
            Out.Put(write = listOf(path to lines.joinToString("\n")), then = then)
        }
    }
}
