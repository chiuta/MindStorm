package tf.trom.mindstorm.core.vault

enum class PKind(val folder: String) { DAY("Daily"), WEEK("Weekly"), MONTH("Monthly"), QUARTER("Quarterly"), YEAR("Yearly") }

/** Note periodice: zilnice, săptămânale (ISO), lunare, trimestriale, anuale; calendar, „în această zi", hartă de activitate. */
object Periodic {
    private val dayRe = Regex("""^(\d{4}-\d{2}-\d{2})$""")
    private val weekRe = Regex("""^(\d{4})-W(\d{2})$""")
    private val monthRe = Regex("""^(\d{4})-(\d{2})$""")
    private val quarterRe = Regex("""^(\d{4})-Q([1-4])$""")
    private val yearRe = Regex("""^(\d{4})$""")

    fun name(k: PKind, date: String): String {
        val y = DateX.pad(DateX.parse(date)?.y ?: 0, 4)
        return when (k) {
            PKind.DAY -> date
            PKind.WEEK -> { val w = DateX.isoWeek(date); DateX.pad(w.first, 4) + "-W" + DateX.pad(w.second, 2) }
            PKind.MONTH -> date.substring(0, 7)
            PKind.QUARTER -> y + "-Q" + DateX.quarter(date)
            PKind.YEAR -> y
        }
    }

    fun path(k: PKind, date: String): String = k.folder + "/" + name(k, date) + ".md"

    /** Prima zi a perioadei care conține [date]. */
    fun start(k: PKind, date: String): String = when (k) {
        PKind.DAY -> date
        PKind.WEEK -> DateX.startOfWeek(date)
        PKind.MONTH -> DateX.startOfMonth(date)
        PKind.QUARTER -> { val c = DateX.parse(date)!!; DateX.pad(c.y, 4) + "-" + DateX.pad((DateX.quarter(date) - 1) * 3 + 1, 2) + "-01" }
        PKind.YEAR -> DateX.startOfYear(date)
    }

    fun end(k: PKind, date: String): String = when (k) {
        PKind.DAY -> date
        PKind.WEEK -> DateX.endOfWeek(date)
        PKind.MONTH -> DateX.endOfMonth(date)
        PKind.QUARTER -> DateX.endOfMonth(DateX.addMonths(start(k, date), 2))
        PKind.YEAR -> DateX.endOfYear(date)
    }

    /** Perioada vecină: [delta] perioade înainte (+) sau înapoi (-), ca dată de început. */
    fun neighbor(k: PKind, date: String, delta: Int): String = when (k) {
        PKind.DAY -> DateX.addDays(date, delta)
        PKind.WEEK -> DateX.addDays(start(k, date), 7 * delta)
        PKind.MONTH -> DateX.addMonths(start(k, date), delta)
        PKind.QUARTER -> DateX.addMonths(start(k, date), 3 * delta)
        PKind.YEAR -> DateX.addYears(start(k, date), delta)
    }

    /** Ce fel de notă periodică este [path] (după nume) și data ei de început; null dacă nu e. */
    fun parse(path: String): Pair<PKind, String>? {
        val b = Md.baseName(path)
        dayRe.matchEntire(b)?.let { if (DateX.parse(b) != null) return PKind.DAY to b }
        weekRe.matchEntire(b)?.let { m ->
            val y = m.groupValues[1].toInt(); val w = m.groupValues[2].toInt()
            if (w < 1 || w > 53) return null
            return PKind.WEEK to DateX.addDays(DateX.startOfWeek(DateX.pad(y, 4) + "-01-04"), 7 * (w - 1))
        }
        quarterRe.matchEntire(b)?.let { m -> return PKind.QUARTER to (m.groupValues[1] + "-" + DateX.pad((m.groupValues[2].toInt() - 1) * 3 + 1, 2) + "-01") }
        monthRe.matchEntire(b)?.let { m ->
            val mo = m.groupValues[2].toInt()
            if (mo < 1 || mo > 12) return null
            return PKind.MONTH to (b + "-01")
        }
        yearRe.matchEntire(b)?.let { return PKind.YEAR to (b + "-01-01") }
        return null
    }

    private fun link(k: PKind, date: String): String = "[[" + name(k, date) + "]]"

    fun defaultText(k: PKind, date: String): String {
        val title = name(k, date)
        val nav = link(k, neighbor(k, date, -1)) + " · " + link(k, neighbor(k, date, 1))
        return when (k) {
            PKind.DAY -> "# $title\n\n## Tasks\n\n- [ ] \n\n## Notes\n\n"
            PKind.WEEK -> {
                val s = start(k, date)
                val days = (0..6).joinToString("\n") { "- [[" + DateX.addDays(s, it) + "]]" }
                "# $title\n\n$nav\n\n## Days\n\n$days\n\n## Goals\n\n- [ ] \n\n## Review\n\n"
            }
            PKind.MONTH -> "# $title\n\n$nav\n\n## Goals\n\n- [ ] \n\n## Review\n\n"
            PKind.QUARTER -> "# $title\n\n$nav\n\n## Goals\n\n- [ ] \n\n## Review\n\n"
            PKind.YEAR -> "# $title\n\n$nav\n\n## Goals\n\n- [ ] \n\n## Review\n\n"
        }
    }

    /** (cale, text nou) dacă nota nu există încă, altfel (cale, null). Șablonul: `Templates/<Daily|Weekly|…>.md`. */
    fun ensure(v: Vault, k: PKind, date: String, time: String, lang: String): Pair<String, String?> {
        val p = path(k, date)
        if (v.text(p) != null) return p to null
        val tpl = v.text("Templates/" + k.folder + ".md")
        val s = start(k, date)
        val text = if (tpl == null) defaultText(k, date) else Snip.expand(tpl, name(k, date), s, time, lang, "", "", "00000000-0000-4000-8000-000000000000").first
        return p to text
    }

    // ---- calendar ----

    private fun resolveMonth(arg: String, today: String): String? {
        val a = arg.trim().lowercase()
        if (a.isEmpty() || a == "this month" || a == "now") return DateX.startOfMonth(today)
        if (a == "next month") return DateX.startOfMonth(DateX.addMonths(DateX.startOfMonth(today), 1))
        if (a == "last month" || a == "previous month") return DateX.startOfMonth(DateX.addMonths(DateX.startOfMonth(today), -1))
        monthRe.matchEntire(a)?.let { m -> val mo = m.groupValues[2].toInt(); if (mo in 1..12) return a + "-01" }
        DateX.parse(a)?.let { return DateX.startOfMonth(a) }
        return DateX.natural(a, today)?.let { DateX.startOfMonth(it) }
    }

    fun month(arg: String, today: String): String? = resolveMonth(arg, today)

    /** Calendarul unei luni: zilele cu notă se deschid, celelalte creează nota zilei; punctele arată sarcinile deschise cu scadența în ziua respectivă. */
    fun calendar(v: Vault, monthStart: String, today: String): Report {
        val c = DateX.parse(monthStart) ?: return Report("@c_calendar", emptyList())
        val open = TaskParse.all(v).filter { it.isOpen && it.due != null }.groupBy { it.due!! }
        val cells = ArrayList<RCell>()
        val lead = DateX.weekday(monthStart) - 1
        for (i in 0 until lead) cells.add(RCell(""))
        for (d in 1..DateX.daysIn(c.y, c.m)) {
            val date = DateX.pad(c.y, 4) + "-" + DateX.pad(c.m, 2) + "-" + DateX.pad(d, 2)
            val p = v.dailyPath(date)
            val has = v.text(p) != null
            val label = if (date == today) "[$d]" else d.toString()
            cells.add(RCell(label, open[date]?.size ?: 0, if (has) p else null, if (has) null else Act("daily_open", mapOf("when" to date))))
        }
        val prev = DateX.startOfMonth(DateX.addMonths(monthStart, -1)).substring(0, 7)
        val next = DateX.startOfMonth(DateX.addMonths(monthStart, 1)).substring(0, 7)
        val head = (1..7).map { "@t_wd$it" }
        val title = "@t_my|@t_m${c.m}|" + c.y
        return Report(
            "@c_calendar",
            listOf(
                RB.H(title),
                RB.Grid(head, cells),
                RB.L(
                    listOf(
                        RItem("@t_prev_month", act = Act("calendar", mapOf("month" to prev))),
                        RItem("@t_next_month", act = Act("calendar", mapOf("month" to next))),
                        RItem("@t_this_month", act = Act("calendar", mapOf("month" to "this month"))),
                    ),
                ),
            ),
        )
    }

    // ---- în această zi, hartă de activitate ----

    fun dailyNotes(v: Vault): List<Pair<String, String>> = v.paths.mapNotNull { p -> parse(p)?.let { if (it.first == PKind.DAY) it.second to p else null } }.sortedBy { it.first }

    fun onThisDay(v: Vault, date: String): Report {
        val md = date.substring(5)
        val y = date.substring(0, 4)
        val items = ArrayList<RItem>()
        for ((d, p) in dailyNotes(v).reversed()) {
            if (d.substring(5) == md && d.substring(0, 4) != y) {
                val first = Md.body(v.text(p) ?: "").split("\n").firstOrNull { it.isNotBlank() && !it.startsWith("#") }?.trim() ?: ""
                items.add(RItem(d, p, first.take(140)))
            }
        }
        for (p in v.paths) {
            if (parse(p)?.first == PKind.DAY) continue
            val cr = v.info(p)?.props?.get("created")?.toString() ?: continue
            if (cr.length >= 10 && cr.substring(5, 10) == md && cr.substring(0, 4) != y) items.add(RItem(Md.baseName(p), p, cr.take(10)))
        }
        val blocks = ArrayList<RB>()
        blocks.add(RB.H(date.substring(5)))
        if (items.isEmpty()) blocks.add(RB.H("@t_nothing_here")) else blocks.add(RB.L(items))
        return Report("@c_on_this_day", blocks)
    }

    private fun shade(words: Int): Char = if (words <= 0) '·' else if (words <= 50) '░' else if (words <= 150) '▒' else if (words <= 300) '▓' else '█'

    /** (serie curentă, cea mai lungă serie) de zile consecutive cu notă zilnică nevidă, până la [today]. */
    fun streaks(v: Vault, today: String): Pair<Int, Int> {
        val days = dailyNotes(v).filter { (it.second.isNotEmpty()) && Md.body(v.text(it.second) ?: "").isNotBlank() }.mapNotNull { DateX.ed(it.first) }.toSortedSet()
        var best = 0
        var run = 0
        var prev = Int.MIN_VALUE
        for (d in days) { run = if (d == prev + 1) run + 1 else 1; if (run > best) best = run; prev = d }
        val t = DateX.ed(today) ?: return 0 to best
        var cur = 0
        var d = if (days.contains(t)) t else t - 1
        while (days.contains(d)) { cur++; d-- }
        return cur to best
    }

    /** 26 de săptămâni (coloane) × 7 zile (rânduri); culoarea după numărul de cuvinte din nota zilnică. */
    fun heatmap(v: Vault, today: String): Report {
        val weeks = 26
        val first = DateX.addDays(DateX.startOfWeek(today), -7 * (weeks - 1))
        val rows = ArrayList<String>()
        for (wd in 0..6) {
            val sb = StringBuilder()
            for (w in 0 until weeks) {
                val d = DateX.addDays(first, 7 * w + wd)
                sb.append(if (d > today) ' ' else shade(if (v.text(v.dailyPath(d)) != null) v.words(v.dailyPath(d)) else 0))
            }
            rows.add(sb.toString())
        }
        val (cur, best) = streaks(v, today)
        return Report("@c_heatmap", listOf(RB.Mono(rows.joinToString("\n")), RB.H("@t_streak|$cur|$best")))
    }

    fun feed(v: Vault, days: Int): Report {
        val items = dailyNotes(v).reversed().take(days.coerceIn(1, 60)).map { (d, p) ->
            val body = Md.body(v.text(p) ?: "").lines().filter { it.isNotBlank() && !it.startsWith("# ") }.joinToString("\n").trim()
            RItem(d, p, body.take(400))
        }
        return Report("@c_journal_feed", listOf(if (items.isEmpty()) RB.H("@t_nothing_here") else RB.L(items)))
    }
}
