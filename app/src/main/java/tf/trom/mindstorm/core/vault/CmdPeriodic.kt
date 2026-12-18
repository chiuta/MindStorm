package tf.trom.mindstorm.core.vault

/** Comenzile pentru note periodice, calendar, „în această zi”, hartă de activitate, jurnal, legături la date. */
object CmdPeriodic {
    private val noParams: (Ctx) -> List<Param> = { emptyList() }

    private fun note(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, true, params, run)) }
    private fun glob(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, false, params, run)) }

    private fun open(c: Ctx, k: PKind, date: String): Out {
        val (p, text) = Periodic.ensure(c.vault, k, date, c.time, c.lang)
        return if (text == null) Out.Put(open = p) else Out.Put(write = listOf(p to text), open = p)
    }

    private fun dateOf(c: Ctx, a: Map<String, String>): String? {
        val p = (a["when"] ?: "today").trim().ifEmpty { "today" }
        if (DateX.parse(p) != null) return p
        return DateX.natural(p, c.today)
    }

    private fun openCmd(l: MutableList<Cmd>, id: String, k: PKind) {
        glob(l, id, "periodic", { listOf(Param("when", "today")) }) { c, a ->
            val d = dateOf(c, a) ?: return@glob Out.Fail("@m_bad_date")
            open(c, k, d)
        }
    }

    fun add(l: MutableList<Cmd>) {
        openCmd(l, "daily_open", PKind.DAY)
        openCmd(l, "weekly_open", PKind.WEEK)
        openCmd(l, "monthly_open", PKind.MONTH)
        openCmd(l, "quarterly_open", PKind.QUARTER)
        openCmd(l, "yearly_open", PKind.YEAR)

        note(l, "periodic_prev", "periodic", noParams) { c, _ ->
            val (k, d) = Periodic.parse(c.path ?: "") ?: return@note Out.Fail("@m_not_periodic")
            open(c, k, Periodic.neighbor(k, d, -1))
        }
        note(l, "periodic_next", "periodic", noParams) { c, _ ->
            val (k, d) = Periodic.parse(c.path ?: "") ?: return@note Out.Fail("@m_not_periodic")
            open(c, k, Periodic.neighbor(k, d, 1))
        }
        note(l, "periodic_up", "periodic", noParams) { c, _ ->
            // de la o zi la săptămâna ei, de la o săptămână la luna ei, de la lună la trimestru, de la trimestru la an
            val (k, d) = Periodic.parse(c.path ?: "") ?: return@note Out.Fail("@m_not_periodic")
            val up = when (k) { PKind.DAY -> PKind.WEEK; PKind.WEEK -> PKind.MONTH; PKind.MONTH -> PKind.QUARTER; PKind.QUARTER -> PKind.YEAR; PKind.YEAR -> return@note Out.Fail("@m_not_periodic") }
            open(c, up, d)
        }

        glob(l, "calendar", "calendar", { listOf(Param("month", "this month")) }) { c, a ->
            val m = Periodic.month(a["month"] ?: "this month", c.today) ?: return@glob Out.Fail("@m_bad_date")
            Out.Show(Periodic.calendar(c.vault, m, c.today))
        }
        glob(l, "on_this_day", "on_this_day", { listOf(Param("when", "today")) }) { c, a ->
            val d = dateOf(c, a) ?: return@glob Out.Fail("@m_bad_date")
            Out.Show(Periodic.onThisDay(c.vault, d))
        }
        glob(l, "heatmap", "heatmap", noParams) { c, _ -> Out.Show(Periodic.heatmap(c.vault, c.today)) }
        glob(l, "journal_feed", "journal_feed", { listOf(Param("days", "7")) }) { c, a ->
            Out.Show(Periodic.feed(c.vault, (a["days"] ?: "7").trim().toIntOrNull() ?: 7))
        }

        note(l, "date_link", "date_links", noParams) { c, _ ->
            val phrase = c.text.substring(c.s, c.e).trim()
            if (phrase.isEmpty()) return@note Out.Fail("@m_bad_date")
            val iso = DateX.parse(phrase)?.let { phrase } ?: DateX.natural(phrase, c.today) ?: return@note Out.Fail("@m_bad_date")
            val link = if (iso == phrase) "[[$iso]]" else "[[$iso|$phrase]]"
            Out.Edit(c.text.substring(0, c.s) + link + c.text.substring(c.e), c.s + link.length, c.s + link.length)
        }
    }
}
