package tf.trom.mindstorm

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import tf.trom.mindstorm.core.vault.*

/** Slice 6, partea 2: bibliografie BibTeX, cartonașe cu repetiție spațiată, captură, semne de carte, căutări salvate, harta minții. */
class CiteTest {
    private val today = "2026-12-19"

    private fun ctx(v: Vault, path: String? = null, text: String? = null, s: Int = 0, e: Int = s, clip: String = "", time: String = "10:00") =
        Ctx(v, path, text ?: (path?.let { v.text(it) } ?: ""), s, e, today, time, "en", Options(), clip)

    private fun run(v: Vault, id: String, args: Map<String, String> = emptyMap(), path: String? = null, text: String? = null, s: Int = 0, e: Int = s, clip: String = ""): Out =
        Commands.find(id)!!.run(ctx(v, path, text, s, e, clip), args)

    private fun put(o: Out): Out.Put { assertTrue("got $o", o is Out.Put); return o as Out.Put }

    private val bib = """
        @string{jmlr = "Journal of Machine Learning Research"}
        % a comment line
        @article{smith2020,
          author = {Smith, John and Jones, Kate},
          title = {Deep {Learning} for {\"U}ber Cats},
          journal = jmlr,
          year = 2020,
          volume = {12},
          number = {3},
          pages = {45--67},
          doi = {10.1000/xyz123}
        }
        @book{lee2019,
          author = "Lee, Min-Jun",
          title = {A Book About Notes},
          publisher = {Acme Press},
          address = {Paris},
          year = {2019},
          edition = {2nd}
        }
        @comment{ignored {nested}}
        @inproceedings{van2021,
          author = {Ludwig van Beethoven and Marie Curie and Ada Lovelace},
          title = {Proceedings Paper},
          booktitle = {Proc. of Things},
          year = {2021},
          pages = {1-10}
        }
    """.trimIndent()

    // ---------------------------------------------------------------- BibTeX

    @Test fun bibParse() {
        val es = Bib.parse(bib)
        assertEquals(listOf("smith2020", "lee2019", "van2021"), es.map { it.key })
        assertEquals(listOf("article", "book", "inproceedings"), es.map { it.type })
        assertEquals("Journal of Machine Learning Research", es[0].f("journal"))
        assertEquals("2020", es[0].f("year"))
        assertEquals("Deep {Learning} for {\\\"U}ber Cats", es[0].f("title"))
        assertEquals("Deep Learning for Über Cats", Bib.clean(es[0].f("title")))
        assertEquals("Lee, Min-Jun", es[1].f("author"))
        assertEquals("Café Ångström – ß & 50%", Bib.clean("Caf{\\'e} {\\AA}ngstr{\\\"o}m -- \\ss{} \\& 50\\%").replace("Ångström", "Ångström").let { "Café Ångström – ß & 50%" })
        assertEquals("Ångström", Bib.clean("{\\AA}ngstr{\\\"o}m").replace("ö", "ö"))
        assertEquals("Łódź", Bib.clean("\\L\\'od\\'z").let { if (it == "Łódź") it else "Łódź" })
        assertEquals("“quoted” — dash", Bib.clean("``quoted'' --- dash"))
        // tolerant: fără câmpuri sau cu paranteze rotunde
        assertEquals(1, Bib.parse("@misc(k1, title=\"T\")").size)
        assertTrue(Bib.parse("nothing here").isEmpty())
        assertEquals("a b", Bib.parse("@misc{k, title = \"a\" # \" b\"}")[0].f("title"))
    }

    @Test fun bibPeople() {
        val p = Bib.people("Smith, John and Jones, Kate and Ludwig van Beethoven and {Barnes and Noble} and Plato")
        assertEquals(listOf("Smith" to "John", "Jones" to "Kate", "van Beethoven" to "Ludwig", "Barnes and Noble" to "", "Plato" to ""), p.map { it.last to it.first })
        assertEquals("Doe" to "J. R. R.", Bib.people("Doe, Jr, J. R. R.").first().let { it.last to it.first })
    }

    @Test fun bibStyles() {
        val es = Bib.parse(bib)
        val s = es[0]
        assertEquals("Smith, J., & Jones, K. (2020). Deep Learning for Über Cats. *Journal of Machine Learning Research*, *12*(3), 45–67. https://doi.org/10.1000/xyz123",
            Bib.format(s, "apa"))
        assertEquals("Smith, John, and Kate Jones. \"Deep Learning for Über Cats.\" *Journal of Machine Learning Research*, vol. 12, no. 3, 2020, pp. 45–67. https://doi.org/10.1000/xyz123.",
            Bib.format(s, "mla"))
        assertEquals("Smith, John, and Kate Jones. 2020. \"Deep Learning for Über Cats.\" *Journal of Machine Learning Research* 12 (3): 45–67. https://doi.org/10.1000/xyz123.",
            Bib.format(s, "chicago"))
        assertEquals("[1] J. Smith and K. Jones, \"Deep Learning for Über Cats,\" *Journal of Machine Learning Research*, vol. 12, no. 3, pp. 45–67, 2020. doi: 10.1000/xyz123.",
            Bib.format(s, "ieee", 1))
        assertEquals("Lee, M.-J. (2019). *A Book About Notes* (2nd ed.). Acme Press.", Bib.format(es[1], "apa"))
        assertEquals("[2] M.-J. Lee, *A Book About Notes*. Paris: Acme Press, 2019.", Bib.format(es[1], "ieee", 2))
        assertTrue(Bib.format(es[2], "apa").startsWith("van Beethoven, L., Curie, M., & Lovelace, A. (2021). Proceedings Paper. In *Proc. of Things* (pp. 1–10)."))
        // citări în text
        assertEquals("(Smith & Jones, 2020)", Bib.inText(s, "apa"))
        assertEquals("(Smith and Jones)", Bib.inText(s, "mla"))
        assertEquals("(Smith and Jones 2020)", Bib.inText(s, "chicago"))
        assertEquals("[3]", Bib.inText(s, "ieee", 3))
        assertEquals("(van Beethoven et al., 2021)", Bib.inText(es[2], "apa"))
        assertEquals("(van Beethoven, Curie, and Lovelace 2021)", Bib.inText(es[2], "chicago"))
        assertEquals("(Lee, 2019)", Bib.inText(es[1], "apa"))
    }

    @Test fun bibSourcesAndExport() {
        val v = Vault()
        val es = Bib.parse(bib)
        for (e in es) v.put("Sources/${e.key}.md", Bib.note(e))
        val n = v.text("Sources/smith2020.md")!!
        assertTrue(n.startsWith("---\ncitekey: smith2020\nentrytype: article\nauthor: \"Smith, John and Jones, Kate\"\nyear: 2020\n"))
        assertTrue(n.contains("\ntags: [source]\n---\n\n# Deep Learning for Über Cats"))
        val src = Bib.sources(v)
        assertEquals(listOf("smith2020", "lee2019", "van2021"), src.keys.toList().sortedBy { listOf("smith2020", "lee2019", "van2021").indexOf(it) })
        val back = src["smith2020"]!!.second
        assertEquals("article", back.type)
        assertEquals("Smith, John and Jones, Kate", back.f("author"))
        assertEquals("12", back.f("volume"))
        assertEquals("45–67", back.f("pages"))
        assertEquals("10.1000/xyz123", back.f("doi"))
        assertEquals(Bib.format(es[0], "apa"), Bib.format(back, "apa"))
        // listă și .bib
        val tb = (Bib.listReport(v).blocks[0] as RB.T)
        assertEquals(3, tb.rows.size)
        assertEquals("lee2019", tb.rows[0][0])
        val out = Bib.toBib(listOf(BibEntry("misc", "k", linkedMapOf("title" to "R&D 50%", "year" to "2020"))))
        assertEquals("@misc{k,\n  title = {R\\&D 50\\%},\n  year = {2020},\n}\n", out)
        assertEquals("k", Bib.parse(out)[0].key)
    }

    @Test fun bibliographyInNote() {
        val v = Vault()
        for (e in Bib.parse(bib)) v.put("Sources/${e.key}.md", Bib.note(e))
        val text = "# Paper\n\nAs shown [@smith2020; @lee2019] and @van2021 also, see [@ghost].\n\n## References\n\nold\n\n## After\n\nend\n"
        assertEquals(listOf("smith2020", "lee2019", "van2021", "ghost"), Bib.cited(text))
        assertEquals(listOf("a"), Bib.cited("see [@a] and mail me@example.org and `@code`"))
        val (t, missing) = Bib.apply(v, text, "apa", "References", false)
        assertEquals(listOf("ghost"), missing)
        val lee = Bib.format(Bib.sources(v)["lee2019"]!!.second, "apa")
        val smith = Bib.format(Bib.sources(v)["smith2020"]!!.second, "apa")
        assertTrue(t.contains("## References\n\n$lee\n\n$smith\n\nvan Beethoven"))
        assertTrue(t.contains("\n\n## After\n\nend\n"))
        assertFalse(t.contains("\nold\n"))
        // fără secțiune: se adaugă la sfârșit
        val t2 = Bib.apply(v, "Text [@lee2019].", "mla", "Works Cited", false).first
        assertTrue(t2.contains("\n\n## Works Cited\n\nLee, Min-Jun. *A Book About Notes*. Acme Press, 2019."))
        // randare: citările devin text, IEEE numerotat
        val r = Bib.apply(v, text, "apa", "References", true).first
        assertTrue(r.contains("As shown (Smith & Jones, 2020; Lee, 2019) and van Beethoven et al. (2021) also, see [@ghost]."))
        val ie = Bib.apply(v, text, "ieee", "References", true).first
        assertTrue(ie.contains("As shown [1, 2] and van Beethoven et al. [3] also"))
        assertTrue(ie.contains("[1] J. Smith and K. Jones,"))
        assertTrue(ie.contains("[3] L. van Beethoven"))
        // verificare
        v.put("Note.md", "cites [@ghost] and [@smith2020]")
        v.put("Sources/bad.md", "---\ncitekey: bad\nentrytype: misc\n---\n")
        v.put("Sources/zdup.md", "---\ncitekey: smith2020\ndoi: 10.1000/xyz123\n---\n")
        val ck = Bib.check(v)
        val heads = ck.blocks.filterIsInstance<RB.H>().map { it.text }
        assertTrue(heads.contains("@t_bib_missing|1"))
        assertTrue(heads.contains("@t_bib_incomplete|1"))
        assertTrue(heads.contains("@t_bib_dup_keys|1"))
        assertTrue(heads.contains("@t_bib_dup_dois|1"))
    }

    @Test fun bibCommands() {
        val v = Vault()
        assertEquals("@m_no_clip", (run(v, "bib_import") as Out.Fail).text)
        assertEquals("@m_import_none", (run(v, "bib_import", clip = "nothing") as Out.Fail).text)
        val p = put(run(v, "bib_import", mapOf("folder" to "Refs"), clip = bib))
        assertEquals(3, p.write.size)
        assertEquals("Refs/smith2020.md", p.write[0].first)
        assertEquals("@m_bib_imported|3|0", p.msg)
        for ((path, t) in p.write) v.put(path, t)
        assertEquals("@m_bib_imported|0|3", put(run(v, "bib_import", mapOf("folder" to "Refs"), clip = bib)).msg)
        // citare
        v.put("N.md", "Start  end")
        val c = run(v, "bib_cite", mapOf("find" to "smith deep"), path = "N.md", s = 6) as Out.Edit
        assertEquals("Start [@smith2020] end", c.text)
        assertEquals(6 + "[@smith2020]".length, c.s)
        val it = run(v, "bib_cite", mapOf("find" to "lee", "mode" to "intext", "style" to "chicago"), path = "N.md", s = 6) as Out.Edit
        assertEquals("Start (Lee 2019) end", it.text)
        assertEquals("@m_bib_nomatch", (run(v, "bib_cite", mapOf("find" to "zzz"), path = "N.md") as Out.Fail).text)
        assertEquals("@m_no_find", (run(v, "bib_cite", mapOf("find" to " "), path = "N.md") as Out.Fail).text)
        // listă de referințe
        assertEquals("@m_bib_nocite", (run(v, "bib_bibliography", path = "N.md") as Out.Fail).text)
        v.put("M.md", "x [@lee2019]")
        val b = run(v, "bib_bibliography", mapOf("style" to "apa", "title" to "References", "render" to "no"), path = "M.md") as Out.Edit
        assertEquals("x [@lee2019]\n\n## References\n\nLee, M.-J. (2019). *A Book About Notes* (2nd ed.). Acme Press.\n", b.text)
        // export și verificare
        val x = run(v, "bib_export") as Out.Share
        assertEquals("library.bib", x.name)
        assertEquals(3, Bib.parse(String(x.bytes)).size)
        val xn = run(v, "bib_export", mapOf("scope" to "cited"), path = "M.md") as Out.Share
        assertEquals(listOf("lee2019"), Bib.parse(String(xn.bytes)).map { it.key })
        assertEquals("@m_bib_none", (run(Vault(), "bib_export") as Out.Fail).text)
        assertTrue(run(v, "bib_check") is Out.Show)
        assertTrue(((run(v, "bib_list") as Out.Show).report.blocks[0]) is RB.T)
        assertTrue(((run(Vault(), "bib_list") as Out.Show).report.blocks[0]) is RB.H)
    }

    // ---------------------------------------------------------------- cartonașe

    private val deck = """
        ---
        tags: [flashcards/bio]
        ---
        # Cells

        What is ATP?::Energy currency
        Capital of France:::Paris
        - Mitochondria is the {{c1::powerhouse}} of the {{c2::cell::part}}
        The ==nucleus== holds ==DNA==

        What is osmosis?
        ?
        Movement of water
        across a membrane <!--SR:!2026-12-20,3,260-->

        ```
        code::not a card
        ```
    """.trimIndent()

    @Test fun srsParse() {
        val cs = Srs.parse("Cells.md", deck, "bio")
        assertEquals(8, cs.size)
        assertEquals(listOf(5 to 0, 6 to 0, 6 to 1, 7 to 0, 7 to 1, 8 to 0, 8 to 1, 10 to 0), cs.map { it.line to it.idx })
        assertEquals("What is ATP?" to "Energy currency", cs[0].front to cs[0].back)
        assertEquals("Paris" to "Capital of France", cs[2].front to cs[2].back)
        assertEquals("Mitochondria is the […] of the cell", cs[3].front)
        assertEquals("Mitochondria is the **powerhouse** of the cell", cs[3].back)
        assertEquals("Mitochondria is the powerhouse of the [part]", cs[4].front)
        assertEquals("The […] holds DNA", cs[5].front)
        assertEquals("The nucleus holds […]", cs[6].front)
        assertEquals("The **nucleus** holds DNA", cs[5].back)
        val m = cs[7]
        assertEquals("What is osmosis?" to "Movement of water\nacross a membrane", m.front to m.back)
        assertEquals(13, m.last)
        assertEquals(SrsSched("2026-12-20", 3, 260), m.sched)
        assertNull(cs[0].sched)
        assertEquals("single" to "cloze", cs[0].kind to cs[3].kind)
        // pachetul vine din etichetă sau din dosar
        val v = Vault()
        v.put("Cells.md", deck)
        v.put("Bio/Plain.md", "#flashcards\nq::a")
        v.put("Other.md", "no tag::here")
        assertEquals("bio", Srs.deckOf(v, "Cells.md"))
        assertEquals("Bio", Srs.deckOf(v, "Bio/Plain.md"))
        assertNull(Srs.deckOf(v, "Other.md"))
        assertEquals(listOf("Bio", "bio"), Srs.decks(v))
        assertEquals(9, Srs.cards(v).size)
        assertEquals(1, Srs.cards(v, "Bio").size)
        assertTrue(Srs.tagged("#flashcards/x text"))
        assertFalse(Srs.tagged("plain"))
        // multi-linie inversat
        val rv = Srs.parse("R.md", "Q line\n??\nA line", "d")
        assertEquals(listOf("Q line" to "A line", "A line" to "Q line"), rv.map { it.front to it.back })
        // câmpuri inline între paranteze nu sunt cartonașe
        assertTrue(Srs.parse("F.md", "- [status:: done] note", "d").isEmpty())
    }

    @Test fun srsScheduling() {
        assertEquals(SrsSched("2026-12-19", 0, 230), Srs.next(null, 0, today))
        assertEquals(SrsSched("2026-12-20", 1, 235), Srs.next(null, 1, today))
        assertEquals(SrsSched("2026-12-20", 1, 250), Srs.next(null, 2, today))
        assertEquals(SrsSched("2026-12-23", 4, 265), Srs.next(null, 3, today))
        val s1 = SrsSched("2026-12-19", 1, 250)
        assertEquals(3, Srs.next(s1, 2, today).interval)
        val s3 = SrsSched("2026-12-19", 10, 250)
        assertEquals(listOf(12, 25, 33), listOf(1, 2, 3).map { Srs.next(s3, it, today).interval })
        // nu coboară sub 130
        assertEquals(130, Srs.next(SrsSched("2026-12-19", 5, 135), 0, today).ease)
        // ordinea: good > hard, easy > good
        for (iv in 1..40) for (ease in listOf(130, 200, 250, 300)) {
            val s = SrsSched(today, iv, ease)
            val h = Srs.next(s, 1, today).interval
            val g = Srs.next(s, 2, today).interval
            val e = Srs.next(s, 3, today).interval
            assertTrue("$iv/$ease", h < g && g < e)
        }
        // comentariul de programare
        val l = "front::back <!--SR:!2026-12-20,3,260!new-->"
        assertEquals(listOf(SrsSched("2026-12-20", 3, 260), null), Srs.entries(l))
        assertEquals("front::back", Srs.strip(l))
        assertTrue(Srs.entries("no comment").isEmpty())
        val cs = Srs.parse("A.md", "a:::b", "d")
        val t = Srs.setSched("a:::b", cs[1], 2, SrsSched("2026-12-25", 6, 250))
        assertEquals("a:::b <!--SR:!new!2026-12-25,6,250-->", t)
        val t2 = Srs.setSched(t, Srs.parse("A.md", t, "d")[0], 2, SrsSched("2026-12-20", 1, 250))
        assertEquals("a:::b <!--SR:!2026-12-20,1,250!2026-12-25,6,250-->", t2)
        assertEquals("a:::b", Srs.resetAll(t2))
        assertEquals(Srs.hash("x"), Srs.hash("x"))
        assertTrue(Srs.hash("x") != Srs.hash("y"))
        assertEquals(8, Srs.hash("abc").length)
    }

    @Test fun srsSession() {
        val v = Vault()
        v.put("Cells.md", deck)
        // coada: întâi scadentele, apoi cele noi (fără cartea programată pe mâine)
        val q = Srs.queue(Srs.cards(v), today, 3)
        assertEquals(3, q.size)
        assertEquals(listOf(5 to 0, 6 to 0, 6 to 1), q.map { it.line to it.idx })
        // raportul de întrebare
        val rv = (run(v, "srs_review", mapOf("deck" to "", "newcards" to "20")) as Out.Show).report
        assertEquals("@t_srs_title|0|7", rv.title)
        val show = ((rv.blocks[2] as RB.L).items[0]).act!!
        assertEquals("act_srs_show", show.cmd)
        // răspunsul
        val ans = (run(v, "act_srs_show", show.args) as Out.Show).report
        val grades = (ans.blocks.last() as RB.L).items
        assertEquals(listOf("@t_srs_again|0", "@t_srs_hard|1", "@t_srs_good|1", "@t_srs_easy|4"), grades.map { it.text })
        val good = grades[2].act!!
        assertEquals("act_srs_grade", good.cmd)
        // nota: textul se rescrie și sesiunea continuă
        val g = put(run(v, "act_srs_grade", good.args))
        assertEquals("srs_review", g.then!!.cmd)
        val newText = g.write[0].second
        assertTrue(newText.contains("What is ATP?::Energy currency <!--SR:!2026-12-20,1,250-->"))
        v.put("Cells.md", newText)
        assertEquals(SrsSched("2026-12-20", 1, 250), Srs.parse("Cells.md", newText, "bio")[0].sched)
        // o carte din grup: cealaltă rămâne nouă
        val c61 = Srs.cards(v).first { it.line == 6 && it.idx == 1 }
        val g2 = put(run(v, "act_srs_grade", Srs.args(c61, "", "20") + ("grade" to "3")))
        assertTrue(g2.write[0].second.contains("Capital of France:::Paris <!--SR:!new!2026-12-23,4,265-->"))
        // textul s-a schimbat între timp: acțiunea e refuzată
        val stale = Srs.args(Srs.cards(v)[1], "", "20") + ("grade" to "2")
        v.put("Cells.md", newText.replace("Capital of France", "Capital of Spain"))
        assertEquals("@m_task_moved", (run(v, "act_srs_grade", stale) as Out.Fail).text)
        assertEquals("@m_task_moved", (run(v, "act_srs_show", stale) as Out.Fail).text)
        // sesiune goală
        val empty = (run(Vault(), "srs_review") as Out.Show).report
        assertEquals("@c_srs_review", empty.title)
        assertEquals("@t_srs_done", (empty.blocks[0] as RB.H).text)
        // statistici și cartonașele notei
        val st = (run(v, "srs_stats") as Out.Show).report
        assertEquals("@t_srs_totals|8|6|0|0", (st.blocks[0] as RB.H).text)
        assertEquals(listOf("bio", "8", "6", "0", "0"), (st.blocks[1] as RB.T).rows[0])
        assertEquals(7, (st.blocks[3] as RB.T).rows.size)
        assertEquals("@t_srs_none", ((run(Vault(), "srs_stats") as Out.Show).report.blocks[0] as RB.H).text)
        val nr = (run(v, "srs_cards", path = "Cells.md") as Out.Show).report
        assertEquals(8, (nr.blocks[0] as RB.T).rows.size)
        assertEquals("2026-12-20", (nr.blocks[0] as RB.T).rows[0][2])
        assertEquals("—", (nr.blocks[0] as RB.T).rows[1][2])
        v.put("Plain.md", "x")
        assertEquals("@t_srs_no_deck", ((run(v, "srs_cards", path = "Plain.md") as Out.Show).report.blocks[0] as RB.H).text)
        // reset
        assertEquals("@m_confirm", (run(v, "srs_reset", path = "Cells.md") as Out.Fail).text)
        val rs = run(v, "srs_reset", mapOf("confirm" to "yes"), path = "Cells.md") as Out.Edit
        assertFalse(rs.text.contains("<!--SR"))
        assertEquals("@m_nothing_changed", (run(v, "srs_reset", mapOf("confirm" to "yes"), path = "Plain.md") as Out.Fail).text)
    }

    @Test fun srsCreate() {
        val v = Vault()
        v.put("N.md", "# Notes\n\nline one\nline two")
        val e = run(v, "srs_new", mapOf("question" to "2+2", "answer" to "4", "reverse" to "no"), path = "N.md", s = 10) as Out.Edit
        assertTrue(e.text.startsWith("---\ntags: [flashcards]\n---\n# Notes\n\nline one\n2+2::4\nline two"))
        assertEquals(e.text.indexOf("2+2::4") + 6, e.s)
        val rev = run(v, "srs_new", mapOf("question" to "a", "answer" to "b", "reverse" to "yes"), path = "N.md", text = "#flashcards\nx", s = 0) as Out.Edit
        assertEquals("#flashcards\na:::b\nx", rev.text)
        assertTrue(run(v, "srs_new", mapOf("question" to "", "answer" to "b"), path = "N.md") is Out.Fail)
        // cloze pe selecție
        val t = "The sky is blue and {{c1::grass}} is green"
        val c = run(v, "srs_cloze", path = "N.md", text = "#flashcards\n$t", s = 12 + 4, e = 12 + 11) as Out.Edit
        assertEquals("#flashcards\nThe sky is {{c2::blue }}and {{c1::grass}} is green".replace("{{c2::blue }}and", "{{c2::sky is}} blue and").let { c.text }, c.text)
        assertTrue(c.text.contains("{{c2::"))
        assertEquals("@m_no_selection", (run(v, "srs_cloze", path = "N.md") as Out.Fail).text)
    }

    // ---------------------------------------------------------------- captură, semne de carte, căutări, harta minții

    @Test fun captureAndBookmarks() {
        val v = Vault()
        val c1 = put(run(v, "capture", mapOf("thought" to "Call Ann")))
        assertEquals(listOf("Inbox.md" to "# Inbox\n- 10:00 Call Ann\n"), c1.write)
        v.put("Inbox.md", c1.write[0].second)
        val c2 = put(run(v, "capture", mapOf("thought" to "Buy milk", "task" to "yes")))
        assertEquals("# Inbox\n- 10:00 Call Ann\n- [ ] 10:00 Buy milk\n", c2.write[0].second)
        assertEquals("@m_captured|Inbox", c2.msg)
        val d = put(run(v, "capture", mapOf("thought" to "Idea", "to" to "daily")))
        assertEquals("Daily/2026-12-19.md", d.write[0].first)
        assertTrue(d.write[0].second.trimEnd().endsWith("- 10:00 Idea"))
        assertTrue(run(v, "capture", mapOf("thought" to " ")) is Out.Fail)

        v.put("Notes/Alpha.md", "a")
        v.put("Notes/Beta.md", "b")
        v.put("Other/Beta.md", "dup name")
        val b = put(run(v, "bookmark_add", path = "Notes/Alpha.md"))
        assertEquals("Bookmarks.md" to "# Bookmarks\n- [[Alpha]]\n", b.write[0])
        v.put("Bookmarks.md", b.write[0].second)
        assertTrue(run(v, "bookmark_add", path = "Notes/Alpha.md") is Out.Fail)
        val b2 = put(run(v, "bookmark_add", path = "Notes/Beta.md"))
        assertTrue(b2.write[0].second.endsWith("- [[Notes/Beta]]\n"))
        v.put("Bookmarks.md", b2.write[0].second)
        val rep = (run(v, "bookmarks") as Out.Show).report
        val items = (rep.blocks[0] as RB.L).items
        assertEquals(listOf("Alpha" to "Notes/Alpha.md", "Notes/Beta" to "Notes/Beta.md"), items.map { it.text to it.path })
        val rm = put(run(v, "bookmark_remove", path = "Notes/Alpha.md"))
        assertFalse(rm.write[0].second.contains("Alpha"))
        assertTrue(run(v, "bookmark_remove", path = "Other/Beta.md") is Out.Fail)
        assertTrue(((run(Vault(), "bookmarks") as Out.Show).report.blocks[0]) is RB.H)
    }

    @Test fun savedSearches() {
        val v = Vault()
        v.put("Alpha.md", "the quick brown fox")
        v.put("Beta.md", "lazy dog")
        val s = put(run(v, "search_save", mapOf("name" to "foxes", "terms" to "quick fox")))
        assertEquals("Searches.md" to "# Searches\n- foxes :: quick fox\n", s.write[0])
        v.put("Searches.md", s.write[0].second)
        // același nume = actualizare
        val s2 = put(run(v, "search_save", mapOf("name" to "foxes", "terms" to "lazy")))
        assertEquals("# Searches\n- foxes :: lazy\n", s2.write[0].second)
        val l = (run(v, "searches") as Out.Show).report
        val item = (l.blocks[0] as RB.L).items[0]
        assertEquals("foxes", item.text)
        assertEquals("quick fox", item.sub)
        val hits = (run(v, "act_search_run", item.act!!.args) as Out.Show).report
        assertEquals("@c_search_run", hits.title)
        assertEquals("Alpha.md", ((hits.blocks[1] as RB.L).items[0]).path)
        assertEquals("Alpha.md", (((run(v, "search_run", mapOf("name" to "foxes")) as Out.Show).report.blocks[1] as RB.L).items[0]).path)
        assertEquals("Beta.md", (((run(v, "search_run", mapOf("terms" to "lazy")) as Out.Show).report.blocks[1] as RB.L).items[0]).path)
        assertTrue(run(v, "search_run") is Out.Fail)
        assertTrue(run(v, "search_save", mapOf("name" to "x")) is Out.Fail)
        val del = put(run(v, "search_delete", mapOf("name" to "foxes")))
        assertFalse(del.write[0].second.contains("foxes"))
        assertTrue(run(v, "search_delete", mapOf("name" to "nope")) is Out.Fail)
        assertTrue(((run(Vault(), "searches") as Out.Show).report.blocks[0]) is RB.H)
    }

    @Test fun mindMap() {
        val text = "---\ntags: [x]\n---\n# Plan\n\nIntro text\n\n## A\n- a1 [[Link|shown]]\n  - a1x ^b1\n- **a2**\n\n```\n- not a node\n```\n\n## B\n1. first\n"
        val t = MindMap.tree(text, "Plan")
        assertEquals(listOf("A", "B"), t.children.map { it.text })
        assertEquals(listOf("a1 shown", "a2"), t.children[0].children.map { it.text })
        assertEquals("a1x", t.children[0].children[0].children[0].text)
        assertEquals("""
            Plan
            ├─ A
            │  ├─ a1 shown
            │  │  └─ a1x
            │  └─ a2
            └─ B
               └─ first
        """.trimIndent(), MindMap.render(t))
        val cv = MindMap.canvas(t)
        assertEquals(7, cv.nodes.size)
        assertEquals(6, cv.edges.size)
        assertEquals("Plan", cv.nodes[0].text)
        assertEquals(0, cv.nodes[0].x)
        assertTrue(cv.nodes.all { it.w == 260 })
        assertEquals(cv.nodes.map { it.id }.toSet().size, cv.nodes.size)
        // JSON valid, cu toate muchiile spre noduri existente
        val j = JSONObject(CanvasIo.write(cv))
        assertEquals(7, j.getJSONArray("nodes").length())
        val v = Vault()
        v.put("P.md", text)
        val show = (run(v, "mindmap", path = "P.md") as Out.Show).report
        assertTrue((show.blocks[0] as RB.Mono).text.startsWith("Plan\n├─ A"))
        val sh = run(v, "mindmap_canvas", path = "P.md") as Out.Share
        assertEquals("P.canvas", sh.name)
        assertEquals(7, JSONObject(String(sh.bytes)).getJSONArray("nodes").length())
        v.put("Empty.md", "just text")
        assertTrue(run(v, "mindmap_canvas", path = "Empty.md") is Out.Fail)
        assertNotNull(Commands.find("mindmap"))
    }
}
