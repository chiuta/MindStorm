package tf.trom.mindstorm.core.vault

/** Cartonașe cu repetiție spațiată: crearea, sesiunea de învățat (prin rapoarte), statistici. */
object CmdLearn {
    private val YESNO = listOf("no", "yes")
    private val noParams: (Ctx) -> List<Param> = { emptyList() }
    private fun note(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, true, params, run)) }
    private fun glob(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, false, params, run)) }
    private fun arg(a: Map<String, String>, k: String): String = (a[k] ?: "").trim()

    private fun limit(a: Map<String, String>): Int = (arg(a, "newcards").toIntOrNull() ?: 20).coerceIn(0, 1000)

    fun add(l: MutableList<Cmd>) {
        note(l, "srs_new", "srs_new", { listOf(Param("question"), Param("answer"), Param("reverse", "no", YESNO)) }) { c, a ->
            val q = arg(a, "question")
            val ans = arg(a, "answer")
            if (q.isEmpty() || ans.isEmpty()) return@note Out.Fail("@m_no_find")
            val card = q.replace("\n", " ") + (if (arg(a, "reverse") == "yes") ":::" else "::") + ans.replace("\n", " ")
            // linia nouă vine după linia cursorului
            val eol = c.text.indexOf('\n', c.e).let { if (it < 0) c.text.length else it }
            var t = c.text.substring(0, eol) + "\n" + card + c.text.substring(eol)
            var pos = eol + 1 + card.length
            if (!Srs.tagged(t)) {
                val before = t.length
                t = Props.addItem(t, "tags", "flashcards")
                pos += t.length - before
            }
            Out.Edit(t, pos, pos)
        }

        note(l, "srs_cloze", "srs_new", noParams) { c, _ ->
            if (c.s == c.e) return@note Out.Fail("@m_no_selection")
            val ls = c.text.lastIndexOf('\n', c.s - 1) + 1
            val le = c.text.indexOf('\n', c.e).let { if (it < 0) c.text.length else it }
            val n = (Regex("""\{\{c(\d+)::""").findAll(c.text.substring(ls, le)).map { it.groupValues[1].toInt() }.maxOrNull() ?: 0) + 1
            val ins = "{{c$n::" + c.text.substring(c.s, c.e) + "}}"
            var t = c.text.substring(0, c.s) + ins + c.text.substring(c.e)
            var pos = c.s + ins.length
            if (!Srs.tagged(t)) {
                val before = t.length
                t = Props.addItem(t, "tags", "flashcards")
                pos += t.length - before
            }
            Out.Edit(t, pos, pos)
        }

        note(l, "srs_cards", "srs_cards", noParams) { c, _ -> Out.Show(Srs.noteReport(c.vault, c.path!!, c.today)) }

        glob(l, "srs_review", "srs_review", { c -> listOf(Param("deck", "", listOf("") + Srs.decks(c.vault)), Param("newcards", "20")) }) { c, a ->
            Out.Show(Srs.review(c.vault, arg(a, "deck"), limit(a), c.today))
        }

        glob(l, "srs_stats", "srs_stats", noParams) { c, _ -> Out.Show(Srs.stats(c.vault, c.today)) }

        note(l, "srs_reset", "srs_reset", { listOf(Param("confirm", "no", YESNO)) }) { c, a ->
            if (arg(a, "confirm") != "yes") return@note Out.Fail("@m_confirm")
            val t = Srs.resetAll(c.text)
            if (t == c.text) Out.Fail("@m_nothing_changed") else Out.Edit(t, c.s.coerceAtMost(t.length), c.e.coerceAtMost(t.length))
        }

        // acțiuni din sesiunea de învățat (ascunse din liste)
        l.add(Cmd("act_srs_show", "srs_review", false, noParams) { c, a ->
            val card = Srs.find(c.vault, arg(a, "path"), arg(a, "line").toIntOrNull() ?: -1, arg(a, "idx").toIntOrNull() ?: 0, arg(a, "h"))
                ?: return@Cmd Out.Fail("@m_task_moved")
            Out.Show(Srs.answer(card, arg(a, "deck"), limit(a), c.today))
        })
        l.add(Cmd("act_srs_grade", "srs_review", false, noParams) { c, a ->
            val path = arg(a, "path")
            val card = Srs.find(c.vault, path, arg(a, "line").toIntOrNull() ?: -1, arg(a, "idx").toIntOrNull() ?: 0, arg(a, "h"))
                ?: return@Cmd Out.Fail("@m_task_moved")
            val g = (arg(a, "grade").toIntOrNull() ?: 2).coerceIn(0, 3)
            val count = Srs.parse(path, c.vault.text(path) ?: "", card.deck).count { it.line == card.line }
            val t = Srs.setSched(c.vault.text(path) ?: "", card, count, Srs.next(card.sched, g, c.today))
            Out.Put(write = listOf(path to t), then = Act("srs_review", mapOf("deck" to arg(a, "deck"), "newcards" to limit(a).toString())))
        })
    }
}
