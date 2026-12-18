package tf.trom.mindstorm.core.vault

/**
 * O sarcină cu toate câmpurile ei. Sintaxa: `- [ ] text 📅 2026-12-31 ⏳ … 🛫 … ✅ … ➕ … ❌ …`, prioritate 🔺⏫🔼🔽⏬,
 * repetare `🔁 every week`, sau câmpuri de tip `[due:: 2026-12-31]`.
 */
data class TaskX(
    val path: String, val line: Int, val raw: String, val indent: String, val status: Char, val desc: String,
    val due: String?, val scheduled: String?, val start: String?, val done: String?, val created: String?, val cancelled: String?,
    /** 0 cea mai mare … 3 fără … 5 cea mai mică. */
    val pri: Int, val recur: String?, val id: String?, val depends: List<String>, val tags: List<String>, val heading: String,
) {
    val isDone: Boolean get() = status == 'x' || status == 'X'
    val isCancelled: Boolean get() = status == '-'
    val isOpen: Boolean get() = !isDone && !isCancelled
    val type: String get() = if (isDone) "DONE" else if (isCancelled) "CANCELLED" else if (status == '/') "IN_PROGRESS" else "TODO"

    /** Data după care se așază în agendă: scadența, altfel programarea, altfel începutul. */
    val date: String? get() = due ?: scheduled ?: start
}

object TaskParse {
    val priNames = listOf("highest", "high", "medium", "none", "low", "lowest")
    val priEmoji = listOf("🔺", "⏫", "🔼", "", "🔽", "⏬")

    private val lineRe = Regex("""^(\s*)([-*+]|\d+[.)])\s+\[(.)]\s+(.*)$""")
    private val blockId = Regex("""\s+\^[A-Za-z0-9\-]+\s*$""")
    private const val END = """(?=\s*(?:📅|⏳|🛫|✅|➕|❌|🔺|⏫|🔼|🔽|⏬|🆔|⛔|🔁)|\s*$)"""
    private val dated = Regex("""(📅|⏳|🛫|✅|➕|❌)\s*(\d{4}-\d{2}-\d{2})""")
    private val dv = Regex("""[\[(]\s*(due|scheduled|start|completion|created|cancelled|priority|repeat)::\s*([^\])]*?)\s*[\])]""")
    private val priRe = Regex("""🔺|⏫|🔼|🔽|⏬""")
    private val recRe = Regex("""🔁\s*(.*?)$END""")
    private val idRe = Regex("""🆔\s*([A-Za-z0-9_\-]+)""")
    private val depRe = Regex("""⛔\s*([A-Za-z0-9_\-]+(?:\s*,\s*[A-Za-z0-9_\-]+)*)""")
    private val tagRe = Regex("""(?<![\p{L}\p{N}_/&#\\])#([\p{L}\p{N}_\-/]*\p{L}[\p{L}\p{N}_\-/]*)""")
    private val spaces = Regex("""\s+""")

    fun isTask(raw: String): Boolean = lineRe.matches(raw)

    fun parse(path: String, n: Int, raw: String, heading: String): TaskX? {
        val m = lineRe.matchEntire(raw) ?: return null
        var rest = blockId.replace(m.groupValues[4], "")
        val f = HashMap<String, String>()
        for (x in dated.findAll(rest)) {
            val k = when (x.groupValues[1]) { "📅" -> "due"; "⏳" -> "scheduled"; "🛫" -> "start"; "✅" -> "done"; "➕" -> "created"; else -> "cancelled" }
            f[k] = x.groupValues[2]
        }
        rest = dated.replace(rest, " ")
        var pri = 3
        var recur: String? = null
        for (x in dv.findAll(rest)) {
            val v = x.groupValues[2].trim()
            when (x.groupValues[1]) {
                "due" -> f["due"] = v
                "scheduled" -> f["scheduled"] = v
                "start" -> f["start"] = v
                "completion" -> f["done"] = v
                "created" -> f["created"] = v
                "cancelled" -> f["cancelled"] = v
                "priority" -> { val i = priNames.indexOf(v.lowercase()); if (i >= 0) pri = i }
                "repeat" -> recur = v.ifBlank { null }
            }
        }
        rest = dv.replace(rest, " ")
        priRe.find(rest)?.let { pri = priEmoji.indexOf(it.value) }
        rest = priRe.replace(rest, " ")
        recRe.find(rest)?.let { recur = it.groupValues[1].trim().ifBlank { null } }
        rest = recRe.replace(rest, " ")
        val id = idRe.find(rest)?.groupValues?.get(1)
        rest = idRe.replace(rest, " ")
        val deps = depRe.find(rest)?.groupValues?.get(1)?.split(",")?.map { it.trim() }?.filter { it.isNotEmpty() } ?: emptyList()
        rest = depRe.replace(rest, " ")
        val desc = spaces.replace(rest, " ").trim()
        val tags = tagRe.findAll(desc).map { it.groupValues[1] }.toList()
        return TaskX(path, n, raw, m.groupValues[1], m.groupValues[3][0], desc, f["due"], f["scheduled"], f["start"], f["done"], f["created"], f["cancelled"], pri, recur, id, deps, tags, heading)
    }

    /** Toate sarcinile din vault (fără cele din blocuri de cod), cu titlul secțiunii în care se află. */
    fun all(v: Vault): List<TaskX> {
        val out = ArrayList<TaskX>()
        for (p in v.paths) {
            val info = v.info(p) ?: continue
            if (info.tasks.isEmpty()) continue
            val lines = (v.text(p) ?: "").split("\n")
            for (t in info.tasks) {
                val raw = lines.getOrNull(t.line) ?: continue
                val h = info.headings.lastOrNull { it.line < t.line }?.text ?: ""
                parse(p, t.line, raw, h)?.let { out.add(it) }
            }
        }
        return out
    }
}

/** Modificări pe linia unei sarcini; fiecare întoarce linia nouă. */
object TaskEdit {
    private val head = Regex("""^(\s*(?:[-*+]|\d+[.)])\s+\[)(.)(]\s+)(.*)$""")
    private val blockId = Regex("""\s+\^[A-Za-z0-9\-]+\s*$""")
    private val emojiOf = mapOf("due" to "📅", "scheduled" to "⏳", "start" to "🛫", "done" to "✅", "created" to "➕", "cancelled" to "❌")
    private val spaces2 = Regex("""\s{2,}""")

    fun setStatus(raw: String, ch: Char): String {
        val m = head.matchEntire(raw) ?: return raw
        return m.groupValues[1] + ch + m.groupValues[3] + m.groupValues[4]
    }

    /** Taie spațiile duble rămase după ștergerea unui câmp (indentarea rămâne). */
    private fun tidy(raw: String): String {
        val m = head.matchEntire(raw) ?: return raw
        return m.groupValues[1] + m.groupValues[2] + m.groupValues[3] + spaces2.replace(m.groupValues[4], " ").trimEnd()
    }

    /** Adaugă [tok] la sfârșitul sarcinii, înainte de un eventual `^id` de bloc. */
    private fun append(raw: String, tok: String): String {
        val b = blockId.find(raw)
        return if (b == null) raw.trimEnd() + " " + tok else raw.substring(0, b.range.first).trimEnd() + " " + tok + raw.substring(b.range.first)
    }

    /** Pune (sau scoate, când [date] e null) o dată: câmpul e `due`, `scheduled`, `start`, `done`, `created` sau `cancelled`. */
    fun setDate(raw: String, field: String, date: String?): String {
        val e = emojiOf[field] ?: return raw
        val re = Regex(Regex.escape(e) + """\s*\d{4}-\d{2}-\d{2}""")
        val key = if (field == "done") "completion" else field
        val dvRe = Regex("""[\[(]\s*""" + key + """::\s*[^\])]*?\s*[\])]""")
        if (re.containsMatchIn(raw)) {
            return if (date == null) tidy(re.replace(raw, "")) else re.replaceFirst(raw, "$e $date").let { r -> r }
        }
        if (dvRe.containsMatchIn(raw)) {
            return if (date == null) tidy(dvRe.replace(raw, "")) else dvRe.replace(raw) { "[$key:: $date]" }
        }
        return if (date == null) raw else append(raw, "$e $date")
    }

    fun setPriority(raw: String, pri: Int): String {
        val re = Regex("""🔺|⏫|🔼|🔽|⏬""")
        val e = TaskParse.priEmoji.getOrElse(pri) { "" }
        if (re.containsMatchIn(raw)) return if (e.isEmpty()) tidy(re.replace(raw, "")) else re.replace(raw) { e }
        return if (e.isEmpty()) raw else append(raw, e)
    }

    fun setRecur(raw: String, rule: String?): String {
        val re = Regex("""🔁\s*.*?(?=\s*(?:📅|⏳|🛫|✅|➕|❌|🔺|⏫|🔼|🔽|⏬|🆔|⛔|🔁)|\s*$)""")
        if (re.containsMatchIn(raw)) return if (rule.isNullOrBlank()) tidy(re.replace(raw, "")) else re.replace(raw) { "🔁 " + rule.trim() }
        return if (rule.isNullOrBlank()) raw else append(raw, "🔁 " + rule.trim())
    }

    /** Bifează sau debifează. La bifare: stare `x`, data `✅`, iar o sarcină repetitivă primește următoarea apariție sub ea. */
    fun toggle(raw: String, today: String, doneDate: Boolean, recur: Boolean): List<String> {
        val t = TaskParse.parse("", 0, raw, "") ?: return listOf(raw)
        if (t.isDone) return listOf(setDate(setStatus(raw, ' '), "done", null))
        var s = setDate(setStatus(raw, 'x'), "cancelled", null)
        if (doneDate) s = setDate(s, "done", today)
        val out = arrayListOf(s)
        if (recur && t.recur != null) nextOccurrence(raw, t, today)?.let { out.add(it) }
        return out
    }

    fun nextOccurrence(raw: String, t: TaskX, today: String): String? {
        val rule = Recur.parse(t.recur ?: return null) ?: return null
        val base = t.date ?: today
        val ref = if (rule.whenDone) today else base
        val nb = Recur.next(rule, ref)
        val delta = (DateX.ed(nb) ?: return null) - (DateX.ed(base) ?: return null)
        var s = setDate(setDate(setStatus(raw, ' '), "done", null), "cancelled", null)
        var any = false
        for ((f, v) in listOf("due" to t.due, "scheduled" to t.scheduled, "start" to t.start)) {
            if (v != null) { s = setDate(s, f, DateX.addDays(v, delta)); any = true }
        }
        if (!any) s = setDate(s, "due", nb)
        return s
    }
}

/** Regula de repetare: „every day / 3 days / weekday / week on Monday, Friday / month on the 15th / year [when done]". */
data class Rule(val unit: Char, val n: Int, val days: List<Int>, val dom: Int, val weekdaysOnly: Boolean, val whenDone: Boolean)

object Recur {
    private val names = listOf("mon", "tue", "wed", "thu", "fri", "sat", "sun")
    private val nUnit = Regex("""^(\d+)?\s*(day|week|month|year)s?(?:\s+on\s+(.+))?$""")
    private val sepRe = Regex("""\s*(?:,|&|\band\b)\s*""")
    private val domRe = Regex("""^(?:the\s+)?(\d{1,2})(?:st|nd|rd|th)?$""")

    private fun days(s: String): List<Int>? {
        val out = ArrayList<Int>()
        for (p in s.split(sepRe)) {
            val w = p.trim()
            if (w.length < 3) return null
            val i = names.indexOf(w.substring(0, 3))
            if (i < 0) return null
            out.add(i + 1)
        }
        return if (out.isEmpty()) null else out.sorted()
    }

    private fun dom(s: String): Int? {
        val t = s.trim()
        if (t == "last" || t == "the last" || t == "last day") return -1
        val m = domRe.matchEntire(t) ?: return null
        val d = m.groupValues[1].toInt()
        return if (d in 1..31) d else null
    }

    fun parse(src: String): Rule? {
        var t = src.trim().lowercase()
        val whenDone = t.endsWith("when done")
        if (whenDone) t = t.removeSuffix("when done").trim()
        t = when (t) { "daily" -> "every day"; "weekly" -> "every week"; "monthly" -> "every month"; "yearly", "annually" -> "every year"; else -> t }
        if (!t.startsWith("every")) return null
        t = t.removePrefix("every").trim()
        if (t == "weekday") return Rule('d', 1, emptyList(), 0, true, whenDone)
        val m = nUnit.matchEntire(t)
        if (m != null) {
            val n = (m.groupValues[1].toIntOrNull() ?: 1).coerceAtLeast(1)
            val u = m.groupValues[2][0]
            val tail = m.groupValues[3]
            var ds: List<Int> = emptyList()
            var dm = 0
            if (tail.isNotEmpty()) {
                if (u == 'w') ds = days(tail) ?: return null
                else if (u == 'm') dm = dom(tail) ?: return null
                else return null
            }
            return Rule(u, n, ds, dm, false, whenDone)
        }
        val ds = days(t) ?: return null
        return Rule('w', 1, ds, 0, false, whenDone)
    }

    fun next(r: Rule, ref: String): String {
        if (r.weekdaysOnly) {
            var d = DateX.addDays(ref, 1)
            while (DateX.weekday(d) >= 6) d = DateX.addDays(d, 1)
            return d
        }
        if (r.unit == 'd') return DateX.addDays(ref, r.n)
        if (r.unit == 'w') {
            if (r.days.isEmpty()) return DateX.addDays(ref, 7 * r.n)
            val wk = DateX.startOfWeek(ref)
            var d = DateX.addDays(ref, 1)
            for (i in 0 until 14) { if (DateX.weekday(d) in r.days) break; d = DateX.addDays(d, 1) }
            if (r.n > 1 && DateX.startOfWeek(d) != wk) d = DateX.addDays(d, 7 * (r.n - 1))
            return d
        }
        if (r.unit == 'm') {
            val d = DateX.addMonths(ref, r.n)
            if (r.dom == 0) return d
            val c = DateX.parse(d) ?: return d
            val last = DateX.daysIn(c.y, c.m)
            val day = if (r.dom == -1) last else minOf(r.dom, last)
            return DateX.pad(c.y, 4) + "-" + DateX.pad(c.m, 2) + "-" + DateX.pad(day, 2)
        }
        return DateX.addYears(ref, r.n)
    }
}

/** Interogări de sarcini, câte un filtru pe linie (sau separate prin „;"), plus `sort by`, `group by`, `limit`. */
class TQuery(val filters: List<(TaskX) -> Boolean>, val sorts: List<Pair<String, Boolean>>, val group: String?, val groupReverse: Boolean, val limit: Int?, val error: String?)

object TaskQuery {
    private val dateFields = listOf("due", "scheduled", "start", "created", "done", "cancelled")
    private val ranks = mapOf("highest" to 0, "high" to 1, "medium" to 2, "none" to 3, "low" to 4, "lowest" to 5)
    private val sortRe = Regex("""^sort by\s+([\w.]+)(\s+reverse)?$""")
    private val groupRe = Regex("""^group by\s+([\w.]+)(\s+reverse)?$""")
    private val limitRe = Regex("""^limit(?: to)?\s+(\d+)(?:\s+tasks?)?$""")

    private fun fieldOf(t: TaskX, f: String): String? = when (f) {
        "due" -> t.due; "scheduled" -> t.scheduled; "start" -> t.start; "created" -> t.created; "done" -> t.done; "cancelled" -> t.cancelled
        else -> null
    }

    /** O dată sau un interval din limbaj natural: întoarce (de la, până la) sau null. */
    private fun range(phrase: String, today: String): Pair<String, String>? {
        val p = phrase.trim().lowercase()
        when (p) {
            "this week" -> return DateX.startOfWeek(today) to DateX.endOfWeek(today)
            "next week" -> { val s = DateX.addDays(DateX.startOfWeek(today), 7); return s to DateX.addDays(s, 6) }
            "last week" -> { val s = DateX.addDays(DateX.startOfWeek(today), -7); return s to DateX.addDays(s, 6) }
            "this month" -> return DateX.startOfMonth(today) to DateX.endOfMonth(today)
            "next month" -> { val s = DateX.startOfMonth(DateX.addMonths(DateX.startOfMonth(today), 1)); return s to DateX.endOfMonth(s) }
            "last month" -> { val s = DateX.startOfMonth(DateX.addMonths(DateX.startOfMonth(today), -1)); return s to DateX.endOfMonth(s) }
            "this year" -> return DateX.startOfYear(today) to DateX.endOfYear(today)
        }
        val d = DateX.parse(p) ?.let { p } ?: DateX.natural(p, today) ?: return null
        return d to d
    }

    private fun dateFilter(f: String, rest: String, today: String): ((TaskX) -> Boolean)? {
        val r = rest.trim()
        val lower = r.lowercase()
        fun on(a: String, b: String): (TaskX) -> Boolean = { t -> fieldOf(t, f)?.let { it >= a && it <= b } ?: false }
        if (lower.startsWith("on or before ")) { val x = range(r.substring(13), today) ?: return null; return { t -> fieldOf(t, f)?.let { it <= x.second } ?: false } }
        if (lower.startsWith("on or after ")) { val x = range(r.substring(12), today) ?: return null; return { t -> fieldOf(t, f)?.let { it >= x.first } ?: false } }
        if (lower.startsWith("before ")) { val x = range(r.substring(7), today) ?: return null; return { t -> fieldOf(t, f)?.let { it < x.first } ?: false } }
        if (lower.startsWith("after ")) { val x = range(r.substring(6), today) ?: return null; return { t -> fieldOf(t, f)?.let { it > x.second } ?: false } }
        if (lower.startsWith("in ") && r.length > 3) {
            val parts = r.substring(3).trim().split(Regex("""\s+"""))
            if (parts.size == 2) {
                val a = range(parts[0], today) ?: return null
                val b = range(parts[1], today) ?: return null
                return on(a.first, b.second)
            }
            val x = range(r.substring(3), today) ?: return null
            return on(x.first, x.second)
        }
        val body = if (lower.startsWith("on ")) r.substring(3) else r
        val x = range(body, today) ?: return null
        return on(x.first, x.second)
    }

    private fun single(f0: String, today: String): ((TaskX) -> Boolean)? {
        val f = f0.trim()
        val l = f.lowercase()
        when (l) {
            "done" -> return { t -> t.isDone }
            "not done" -> return { t -> !t.isDone }
            "cancelled", "canceled" -> return { t -> t.isCancelled }
            "not cancelled", "not canceled" -> return { t -> !t.isCancelled }
            "overdue" -> return { t -> t.isOpen && (t.due ?: "9999") < today }
            "no due date" -> return { t -> t.due == null }
            "has due date" -> return { t -> t.due != null }
            "no scheduled date" -> return { t -> t.scheduled == null }
            "has scheduled date" -> return { t -> t.scheduled != null }
            "no start date" -> return { t -> t.start == null }
            "has start date" -> return { t -> t.start != null }
            "no done date" -> return { t -> t.done == null }
            "has done date" -> return { t -> t.done != null }
            "no created date" -> return { t -> t.created == null }
            "has created date" -> return { t -> t.created != null }
            "no tags" -> return { t -> t.tags.isEmpty() }
            "has tags" -> return { t -> t.tags.isNotEmpty() }
            "is recurring" -> return { t -> t.recur != null }
            "is not recurring" -> return { t -> t.recur == null }
            "has id" -> return { t -> t.id != null }
            "is blocked", "is not blocked" -> {
                val want = l == "is blocked"
                return { t -> (t.depends.isNotEmpty()) == want }
            }
        }
        for (df in dateFields) {
            if (l.startsWith("$df ")) return dateFilter(df, f.substring(df.length + 1), today)
            if (l == df) return null
        }
        Regex("""^priority\s+(is not|is|above|below)\s+(\w+)$""", RegexOption.IGNORE_CASE).matchEntire(f)?.let { m ->
            val k = ranks[m.groupValues[2].lowercase()] ?: return null
            return when (m.groupValues[1].lowercase()) {
                "is" -> { t -> t.pri == k }
                "is not" -> { t -> t.pri != k }
                "above" -> { t -> t.pri < k }
                else -> { t -> t.pri > k }
            }
        }
        Regex("""^status\.type\s+(is|is not)\s+(\w+)$""", RegexOption.IGNORE_CASE).matchEntire(f)?.let { m ->
            val k = m.groupValues[2].uppercase()
            return if (m.groupValues[1].lowercase() == "is") { t -> t.type == k } else { t -> t.type != k }
        }
        Regex("""^(path|filename|folder|heading|description|tags?)\s+(includes?|does not include|do not include|regex matches|regex does not match)\s+(.+)$""", RegexOption.IGNORE_CASE).matchEntire(f)?.let { m ->
            val what = m.groupValues[1].lowercase()
            val op = m.groupValues[2].lowercase()
            val arg = m.groupValues[3].trim()
            val isRegex = op.startsWith("regex")
            val neg = op.contains("not")
            val rx: Regex? = if (isRegex) {
                val mm = Regex("""^/(.*)/([i]?)$""").matchEntire(arg) ?: return null
                try { Regex(mm.groupValues[1], if (mm.groupValues[2] == "i") setOf(RegexOption.IGNORE_CASE) else emptySet()) } catch (e: Exception) { return null }
            } else null
            fun test(s: String): Boolean = if (rx != null) rx.containsMatchIn(s) else s.contains(arg, true)
            return { t ->
                val hit = when (what) {
                    "path" -> test(t.path)
                    "filename" -> test(Md.baseName(t.path))
                    "folder" -> test(t.path.substringBeforeLast('/', ""))
                    "heading" -> test(t.heading)
                    "description" -> test(t.desc)
                    else -> t.tags.any { test("#$it") || test(it) }
                }
                if (neg) !hit else hit
            }
        }
        return null
    }

    private fun orOf(line: String, today: String): ((TaskX) -> Boolean)? {
        val parts = line.split(Regex("""\s+OR\s+"""))
        val fs = ArrayList<(TaskX) -> Boolean>()
        for (p0 in parts) {
            var p = p0.trim()
            var neg = false
            if (p.startsWith("NOT ")) { neg = true; p = p.substring(4) }
            val f = single(p, today) ?: return null
            fs.add(if (neg) { t -> !f(t) } else f)
        }
        return { t -> fs.any { it(t) } }
    }

    fun parse(src: String, today: String): TQuery {
        val filters = ArrayList<(TaskX) -> Boolean>()
        val sorts = ArrayList<Pair<String, Boolean>>()
        var group: String? = null
        var groupRev = false
        var limit: Int? = null
        for (raw in src.split("\n", ";")) {
            val l = raw.trim()
            if (l.isEmpty()) continue
            val low = l.lowercase()
            val ms = sortRe.matchEntire(low)
            if (ms != null) { sorts.add(ms.groupValues[1] to ms.groupValues[2].isNotEmpty()); continue }
            val mg = groupRe.matchEntire(low)
            if (mg != null) { group = mg.groupValues[1]; groupRev = mg.groupValues[2].isNotEmpty(); continue }
            val ml = limitRe.matchEntire(low)
            if (ml != null) { limit = ml.groupValues[1].toInt(); continue }
            if (low.startsWith("hide ") || low.startsWith("show ") || low == "explain") continue
            val f = orOf(l, today) ?: return TQuery(emptyList(), emptyList(), null, false, null, l)
            filters.add(f)
        }
        return TQuery(filters, sorts, group, groupRev, limit, null)
    }

    fun key(t: TaskX, k: String): String = when (k) {
        "due" -> t.due ?: "9999-99-99"
        "scheduled" -> t.scheduled ?: "9999-99-99"
        "start" -> t.start ?: "9999-99-99"
        "created" -> t.created ?: "9999-99-99"
        "done" -> t.done ?: "9999-99-99"
        "priority" -> t.pri.toString()
        "path" -> t.path.lowercase()
        "filename" -> Md.baseName(t.path).lowercase()
        "description" -> t.desc.lowercase()
        "status", "status.type" -> (if (t.isOpen) "0" else "1") + t.type
        "heading" -> t.heading.lowercase()
        else -> ""
    }

    fun groupName(t: TaskX, k: String): List<String> = when (k) {
        "path" -> listOf(t.path)
        "filename" -> listOf(Md.baseName(t.path))
        "folder" -> listOf(t.path.substringBeforeLast('/', ""))
        "heading" -> listOf(t.heading)
        "due" -> listOf(t.due ?: "")
        "scheduled" -> listOf(t.scheduled ?: "")
        "start" -> listOf(t.start ?: "")
        "done" -> listOf(t.done ?: "")
        "priority" -> listOf(TaskParse.priNames[t.pri])
        "status", "status.type" -> listOf(t.type)
        "tags" -> if (t.tags.isEmpty()) listOf("") else t.tags.map { "#$it" }
        else -> listOf("")
    }

    /** Rulează și întoarce grupele (nume, sarcini); fără `group by` e o singură grupă cu numele "". */
    fun run(v: Vault, q: TQuery, today: String): List<Pair<String, List<TaskX>>> {
        var ts = TaskParse.all(v).filter { t -> q.filters.all { it(t) } }
        for ((k, rev) in q.sorts.reversed()) {
            val cmp = compareBy<TaskX> { key(it, k) }
            ts = ts.sortedWith(if (rev) cmp.reversed() else cmp)
        }
        if (q.sorts.isEmpty()) ts = ts.sortedWith(compareBy<TaskX> { it.path }.thenBy { it.line })
        if (q.limit != null) ts = ts.take(q.limit)
        val g = q.group ?: return listOf("" to ts)
        val m = LinkedHashMap<String, MutableList<TaskX>>()
        for (t in ts) for (n in groupName(t, g)) m.getOrPut(n) { ArrayList() }.add(t)
        var keys = if (g == "priority") m.keys.sortedBy { TaskParse.priNames.indexOf(it) } else m.keys.sortedWith(compareBy<String>({ it.isEmpty() }, { it }))
        if (q.groupReverse) keys = keys.reversed()
        return keys.map { it to (m[it] ?: emptyList()) }
    }
}

/** Rapoarte de sarcini: agendă, interogări, tablă pe zile, planul zilei. */
object TaskView {
    fun glyph(t: TaskX): String = when (t.status) { 'x', 'X' -> "☑"; '/' -> "◐"; '-' -> "☒"; '>' -> "▷"; '<' -> "◁"; else -> "☐" }

    fun badges(t: TaskX): String {
        val b = ArrayList<String>()
        if (t.due != null) b.add("📅 " + t.due)
        if (t.scheduled != null) b.add("⏳ " + t.scheduled)
        if (t.start != null) b.add("🛫 " + t.start)
        if (t.pri != 3) b.add(TaskParse.priEmoji[t.pri])
        if (t.recur != null) b.add("🔁 " + t.recur)
        return b.joinToString(" ")
    }

    /** `re` = comanda care reface raportul după o bifare. */
    fun item(t: TaskX, re: Act?): RItem {
        val args = HashMap<String, String>()
        args["path"] = t.path
        args["line"] = t.line.toString()
        args["text"] = t.raw
        if (re != null) { args["re"] = re.cmd; for ((k, v) in re.args) args["re.$k"] = v }
        val b = badges(t)
        return RItem(glyph(t) + " " + t.desc, t.path, Md.baseName(t.path) + (if (b.isEmpty()) "" else " · $b"), Act("act_task_toggle", args))
    }

    fun list(ts: List<TaskX>, re: Act?): RB = RB.L(ts.map { item(it, re) })

    fun query(v: Vault, src: String, today: String, re: Act?): Report {
        val q = TaskQuery.parse(src, today)
        if (q.error != null) return Report("@c_tasks_query", listOf(RB.H("@m_bad_filter"), RB.Mono(q.error)))
        val groups = TaskQuery.run(v, q, today)
        val blocks = ArrayList<RB>()
        var total = 0
        for ((name, ts) in groups) {
            if (name.isNotEmpty()) blocks.add(RB.H(name))
            blocks.add(list(ts, re))
            total += ts.size
        }
        if (total == 0) blocks.add(RB.H("@t_no_tasks"))
        return Report("@c_tasks_query", blocks)
    }

    /** Agenda: întârziate, azi, mâine, următoarele 7 zile, mai târziu, fără dată. Doar sarcinile deschise. */
    fun buckets(v: Vault, today: String): List<Pair<String, List<TaskX>>> {
        val open = TaskParse.all(v).filter { it.isOpen }
        val tomorrow = DateX.addDays(today, 1)
        val week = DateX.addDays(today, 7)
        fun by(f: (String?) -> Boolean) = open.filter { f(it.date) }.sortedWith(compareBy<TaskX> { it.date ?: "" }.thenBy { it.pri }.thenBy { it.path })
        return listOf(
            "@t_overdue" to by { it != null && it < today },
            "@t_today" to by { it == today },
            "@t_tomorrow" to by { it == tomorrow },
            "@t_next7" to by { it != null && it > tomorrow && it <= week },
            "@t_later" to by { it != null && it > week },
            "@t_undated" to by { it == null },
        )
    }

    fun agenda(v: Vault, today: String, onlyDated: Boolean = false): Report {
        val re = Act("agenda")
        val blocks = ArrayList<RB>()
        var total = 0
        for ((name, ts) in buckets(v, today)) {
            if (ts.isEmpty() || (onlyDated && name == "@t_undated")) continue
            blocks.add(RB.H(name))
            blocks.add(list(ts, re))
            total += ts.size
        }
        if (total == 0) blocks.add(RB.H("@t_no_tasks"))
        return Report("@c_agenda", blocks)
    }

    fun board(v: Vault, today: String): Report {
        val re = Act("agenda_board")
        val cols = buckets(v, today).filter { it.first != "@t_undated" || it.second.isNotEmpty() }
        return Report("@c_agenda_board", listOf(RB.Board(cols.map { (n, ts) -> n to ts.map { item(it, re) } })))
    }
}

/** Planul zilei: sarcini cu ore (`09:00 - 10:30 text`), ordonate. */
object DayPlan {
    private val timeRe = Regex("""^(\d{1,2}):(\d{2})(?:\s*[-–]\s*(\d{1,2}):(\d{2}))?\s+(.*)$""")

    fun minutes(h: String, m: String): Int = h.toInt() * 60 + m.toInt()
    fun fmt(min: Int): String { val x = ((min % 1440) + 1440) % 1440; return DateX.pad(x / 60, 2) + ":" + DateX.pad(x % 60, 2) }

    /** (început, sfârșit sau -1, text) dacă descrierea începe cu o oră. */
    fun parse(desc: String): Triple<Int, Int, String>? {
        val m = timeRe.matchEntire(desc.trim()) ?: return null
        val a = minutes(m.groupValues[1], m.groupValues[2])
        val b = if (m.groupValues[3].isEmpty()) -1 else minutes(m.groupValues[3], m.groupValues[4])
        if (a >= 1440 || b >= 1440 * 2) return null
        return Triple(a, b, m.groupValues[5])
    }

    fun view(v: Vault, date: String): Report {
        val p = v.dailyPath(date)
        val ts = TaskParse.all(v).filter { it.path == p || it.due == date || it.scheduled == date }.distinctBy { it.path + ":" + it.line }
        val timed = ArrayList<Pair<Triple<Int, Int, String>, TaskX>>()
        val loose = ArrayList<TaskX>()
        for (t in ts) { val x = parse(t.desc); if (x != null) timed.add(x to t) else loose.add(t) }
        timed.sortBy { it.first.first }
        val re = Act("plan_view", mapOf("when" to date))
        val blocks = ArrayList<RB>()
        blocks.add(RB.H(date))
        val items = timed.map { (x, t) ->
            val span = fmt(x.first) + (if (x.second >= 0) "–" + fmt(x.second) else "")
            val it = TaskView.item(t, re)
            RItem(TaskView.glyph(t) + " " + span + "  " + x.third, it.path, it.sub, it.act)
        }
        blocks.add(RB.L(items))
        if (loose.isNotEmpty()) { blocks.add(RB.H("@t_undated")); blocks.add(TaskView.list(loose, re)) }
        if (ts.isEmpty()) blocks.add(RB.H("@t_no_tasks"))
        return Report("@c_plan_view", blocks)
    }

    /** Mută toate orele `HH:MM` de la începutul sarcinilor din [lines] cu [delta] minute. */
    fun shift(line: String, delta: Int): String {
        val m = Regex("""^(\s*(?:[-*+]|\d+[.)])\s+\[.]\s+)(\d{1,2}):(\d{2})(?:(\s*[-–]\s*)(\d{1,2}):(\d{2}))?(.*)$""").matchEntire(line) ?: return line
        val a = fmt(minutes(m.groupValues[2], m.groupValues[3]) + delta)
        val b = if (m.groupValues[5].isEmpty()) "" else m.groupValues[4] + fmt(minutes(m.groupValues[5], m.groupValues[6]) + delta)
        return m.groupValues[1] + a + b + m.groupValues[7]
    }
}
