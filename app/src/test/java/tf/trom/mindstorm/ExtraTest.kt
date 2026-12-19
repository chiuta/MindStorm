package tf.trom.mindstorm

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import tf.trom.mindstorm.core.vault.*

/** Slice 7: înlocuire în note și în vault, compararea a două note, export Anki, emoji, adrese web, progresul sarcinilor, totaluri în tabele. */
class ExtraTest {
    private val today = "2026-12-19"

    private fun ctx(v: Vault, path: String? = null, text: String? = null, s: Int = 0, e: Int = s) =
        Ctx(v, path, text ?: (path?.let { v.text(it) } ?: ""), s, e, today, "10:00", "en", Options(), "")

    private fun run(v: Vault, id: String, args: Map<String, String> = emptyMap(), path: String? = null, text: String? = null, s: Int = 0, e: Int = s): Out =
        Commands.find(id)!!.run(ctx(v, path, text, s, e), args)

    private fun rp(find: String, with: String, regex: String = "no", case: String = "no", folder: String = "") =
        mapOf("find" to find, "replace" to with, "regex" to regex, "case" to case, "folder" to folder)

    @Test fun emojiTable() {
        val (t, n) = Emoji.replace("Hi :smile: and :+1: and :nope: at 10:30:45")
        assertEquals("Hi 😄 and 👍 and :nope: at 10:30:45", t)
        assertEquals(2, n)
        assertEquals("`:smile:` 😄" to 1, Emoji.replace("`:smile:` :smile:"))
        assertEquals("```\n:smile:\n```\n🎉" to 1, Emoji.replace("```\n:smile:\n```\n:tada:"))
        assertEquals("a `b 😄" to 1, Emoji.replace("a `b :smile:"))
        assertEquals("⚠\uFE0F", Emoji.table["warning"])
        assertEquals("upside_down_face", Emoji.find("up").first())
        assertTrue(Emoji.find("up").containsAll(listOf("thumbsup", "point_up", "arrow_up")))
        assertTrue(Emoji.find("  ").isEmpty())
        assertEquals(Emoji.table.size, Emoji.table.keys.toSet().size)
        for ((k, v) in Emoji.table) assertTrue(k, v.isNotEmpty() && k == k.lowercase())
    }

    @Test fun emojiCommands() {
        val v = Vault()
        val r = run(v, "emoji_replace", path = "N.md", text = "a :tada: b :unknown: c") as Out.Edit
        assertEquals("a 🎉 b :unknown: c", r.text)
        assertEquals("@m_nothing_changed", (run(v, "emoji_replace", path = "N.md", text = "plain") as Out.Fail).text)
        val sel = run(v, "emoji_replace", path = "N.md", text = ":a: :tada: :tada:", s = 0, e = 10) as Out.Edit
        assertEquals(":a: 🎉 :tada:", sel.text)
        assertEquals(0, sel.s)
        assertEquals("🎉".length + 4, sel.e)
        val ins = run(v, "emoji_insert", mapOf("name" to ":TADA:"), path = "N.md", text = "xy", s = 1) as Out.Edit
        assertEquals("x🎉y", ins.text)
        assertEquals(1 + "🎉".length, ins.s)
        assertEquals("x🥳y", (run(v, "emoji_insert", mapOf("name" to "partying"), path = "N.md", text = "xy", s = 1) as Out.Edit).text)
        assertEquals("@m_no_find", (run(v, "emoji_insert", mapOf("name" to "zzzzzz"), path = "N.md", text = "xy", s = 1) as Out.Fail).text)
    }

    @Test fun findReplaceCore() {
        val lit = FindReplace.regex("a.b", false, false)
        assertEquals("X axb X" to 2, FindReplace.apply("a.b axb A.B", lit, "X", true))
        assertEquals("X axb A.B" to 1, FindReplace.apply("a.b axb A.B", FindReplace.regex("a.b", false, true), "X", true))
        assertEquals("20-10 and 4-3" to 2, FindReplace.apply("10-20 and 3-4", FindReplace.regex("""(\d+)-(\d+)""", true, true), "$2-$1", false))
        assertEquals("$5" to 1, FindReplace.apply("price", FindReplace.regex("price", false, true), "$5", true))
        assertEquals("same" to 0, FindReplace.apply("same", FindReplace.regex("zzz", false, true), "q", true))
        var bad = 0
        try { FindReplace.regex("(", true, true) } catch (e: FindReplace.Bad) { bad++ }
        try { FindReplace.regex("", false, true) } catch (e: FindReplace.Bad) { bad++ }
        try { FindReplace.apply("a", FindReplace.regex("a", true, true), "$9", false) } catch (e: FindReplace.Bad) { bad++ }
        assertEquals(3, bad)
        assertEquals("foo bar", FindReplace.excerpt("x\n  foo bar  \ny", FindReplace.regex("bar", false, true)))
        assertTrue(FindReplace.excerpt("a".repeat(200) + " b", FindReplace.regex("b", false, true)).endsWith("…"))
    }

    @Test fun replaceInNote() {
        val v = Vault()
        val e = run(v, "replace_note", rp("foo", "baz"), path = "N.md", text = "foo Foo bar", s = 3) as Out.Edit
        assertEquals("baz baz bar", e.text)
        assertEquals(3, e.s)
        assertEquals("baz Foo bar", (run(v, "replace_note", rp("foo", "baz", case = "yes"), path = "N.md", text = "foo Foo bar") as Out.Edit).text)
        val sel = run(v, "replace_note", rp("b", "X"), path = "N.md", text = "aaa bbb aaa", s = 4, e = 7) as Out.Edit
        assertEquals("aaa XXX aaa", sel.text)
        assertEquals(4, sel.s)
        assertEquals(7, sel.e)
        assertEquals("@m_nothing_changed", (run(v, "replace_note", rp("zzz", "q"), path = "N.md", text = "abc") as Out.Fail).text)
        assertEquals("@m_no_find", (run(v, "replace_note", rp("", "q"), path = "N.md", text = "abc") as Out.Fail).text)
        assertEquals("@m_bad_pattern", (run(v, "replace_note", rp("(", "q", regex = "yes"), path = "N.md", text = "abc") as Out.Fail).text)
        assertEquals("@m_bad_pattern", (run(v, "replace_note", rp("a", "$9", regex = "yes"), path = "N.md", text = "abc") as Out.Fail).text)
        assertEquals("a-b", (run(v, "replace_note", rp("""\s+""", "-", regex = "yes"), path = "N.md", text = "a  \t b") as Out.Edit).text)
        assertEquals("", (run(v, "replace_note", rp("abc", ""), path = "N.md", text = "abc") as Out.Edit).text)
    }

    @Test fun replaceInVault() {
        val v = Vault()
        v.put("A.md", "foo bar foo")
        v.put("B.md", "none")
        v.put("C/D.md", "Foo")
        val p = run(v, "replace_vault", rp("foo", "baz")) as Out.Put
        assertEquals(listOf("A.md" to "baz bar baz", "C/D.md" to "baz"), p.write.sortedBy { it.first })
        assertEquals("@m_replaced|3|2", p.msg)
        val q = run(v, "replace_vault", rp("foo", "baz", folder = "C")) as Out.Put
        assertEquals(listOf("C/D.md" to "baz"), q.write)
        assertEquals("@m_replaced|1|1", q.msg)
        assertEquals("@m_nothing_changed", (run(v, "replace_vault", rp("foo", "baz", folder = "Nope")) as Out.Fail).text)
        assertEquals("@m_nothing_changed", (run(v, "replace_vault", rp("foo", "foo", case = "yes")) as Out.Fail).text)
        val pre = (run(v, "replace_preview", rp("foo", "baz")) as Out.Show).report
        assertEquals("@c_replace_preview", pre.title)
        assertEquals(RB.H("@t_replace_found|3|2"), pre.blocks[0])
        val apply = (pre.blocks[1] as RB.L).items.single()
        assertEquals("replace_vault", apply.act!!.cmd)
        assertEquals(rp("foo", "baz"), apply.act!!.args)
        val rows = (pre.blocks[2] as RB.L).items
        assertEquals(listOf("A", "C/D"), rows.map { it.text })
        assertEquals("2× foo bar foo", rows[0].sub)
        assertEquals("A.md", rows[0].path)
        assertEquals("@m_bad_pattern", (run(v, "replace_preview", rp("(", "x", regex = "yes")) as Out.Fail).text)
        // un tipar care ar bloca motorul se oprește
        v.put("Big.md", "a".repeat(40) + "!")
        val t0 = System.currentTimeMillis()
        val o = run(v, "replace_vault", rp("(a+)+$", "x", regex = "yes"))
        assertTrue("took ${System.currentTimeMillis() - t0} ms", System.currentTimeMillis() - t0 < 15_000)
        assertTrue(o is Out.Fail || o is Out.Put)
    }

    @Test fun diffNotes() {
        val v = Vault()
        v.put("A.md", "one\ntwo\nthree")
        v.put("B.md", "one\n2\nthree\nfour")
        v.put("C.md", "one\ntwo\nthree")
        val r = (run(v, "diff_notes", mapOf("other" to "B"), path = "A.md") as Out.Show).report
        assertEquals("@c_diff_notes", r.title)
        assertEquals(RB.H("@t_diff_head|B|2|1"), r.blocks[0])
        val d = (r.blocks[1] as RB.Diff).lines
        assertTrue(d.contains('-' to "two"))
        assertTrue(d.contains('+' to "2"))
        assertTrue(d.contains('+' to "four"))
        val same = (run(v, "diff_notes", mapOf("other" to "C"), path = "A.md") as Out.Show).report
        assertEquals(listOf<RB>(RB.H("@t_diff_same")), same.blocks)
        assertEquals("@m_no_note", (run(v, "diff_notes", mapOf("other" to "Nope"), path = "A.md") as Out.Fail).text)
        // fără ghilimele/cale: se acceptă și calea întreagă
        assertTrue(run(v, "diff_notes", mapOf("other" to "B.md"), path = "A.md") is Out.Show)
        // textul din editor (nesalvat) e cel comparat
        val live = (run(v, "diff_notes", mapOf("other" to "C"), path = "A.md", text = "one\nTWO\nthree") as Out.Show).report
        assertEquals(RB.H("@t_diff_head|C|1|1"), live.blocks[0])
    }

    @Test fun ankiExport() {
        val v = Vault()
        v.put("Bio.md", "---\ntags: [flashcards/bio]\n---\nWhat is <ATP>?::Energy & **fuel**\nCapital of France:::Paris\n")
        v.put("Other.md", "---\ntags: [flashcards/other]\n---\nQ::A\n")
        val s = run(v, "srs_export", mapOf("deck" to "bio")) as Out.Share
        assertEquals("flashcards.txt", s.name)
        assertEquals("text/tab-separated-values", s.mime)
        assertEquals(
            "#separator:tab\n#html:true\n#tags column:3\n" +
                "What is &lt;ATP&gt;?\tEnergy &amp; <b>fuel</b>\tbio\n" +
                "Capital of France\tParis\tbio\n" +
                "Paris\tCapital of France\tbio\n",
            String(s.bytes, Charsets.UTF_8),
        )
        val all = String((run(v, "srs_export", mapOf("deck" to "")) as Out.Share).bytes, Charsets.UTF_8)
        assertTrue(all, all.contains("Q\tA\tother\n") && all.contains("\tbio\n"))
        assertEquals("q\ta\tmy_deck\n", AnkiExport.tsv(listOf(Flash("N.md", 0, 0, 0, "single", "q", "a", null, "my deck"))).lines().drop(3).joinToString("\n"))
        assertEquals("@m_no_cards", (run(v, "srs_export", mapOf("deck" to "zzz")) as Out.Fail).text)
        assertEquals("@m_no_cards", (run(Vault(), "srs_export", mapOf("deck" to "")) as Out.Fail).text)
        // cartonaș pe mai multe linii: rândurile devin <br>
        val m = Vault()
        m.put("M.md", "#flashcards/x\n\nLine one\nline two\n?\nAnswer\nmore\n")
        val t = String((run(m, "srs_export", mapOf("deck" to "")) as Out.Share).bytes, Charsets.UTF_8)
        assertTrue(t, t.contains("Line one<br>line two\tAnswer<br>more\tx\n"))
    }

    @Test fun urlsReport() {
        val v = Vault()
        v.put("A.md", "See https://example.com/a, and (https://www.Example.com/b). Also https://example.com/a again.\n```\nhttps://code.example/x\n```\n")
        v.put("B.md", "[x](https://other.org/p?q=1) and http://localhost/skip https://example.com/a.")
        assertEquals(listOf("https://example.com/a", "https://www.Example.com/b", "https://example.com/a"), Urls.inText(v.text("A.md")!!))
        assertEquals("example.com", Urls.host("https://www.Example.com:8080/b?x#y"))
        val r = (run(v, "urls_report") as Out.Show).report
        assertEquals(RB.H("@t_urls_head|5|3|2"), r.blocks[0])
        val t = r.blocks[1] as RB.T
        assertEquals(listOf("@t_col_url", "@t_col_uses", "@t_col_note"), t.cols)
        assertEquals(listOf(
            listOf("https://example.com/a", "3", "A"),
            listOf("https://other.org/p?q=1", "1", "B"),
            listOf("https://www.Example.com/b", "1", "A"),
        ), t.rows)
        assertEquals(listOf("A.md", "B.md", "A.md"), t.paths)
        assertEquals(RB.H("@t_urls_sites"), r.blocks[2])
        assertEquals(listOf(listOf("example.com", "4"), listOf("other.org", "1")), (r.blocks[3] as RB.T).rows)
        assertEquals("@m_urls_none", (run(Vault(), "urls_report") as Out.Fail).text)
    }

    private val plan = "# Plan\n- [x] a\n- [ ] b\n- [-] c\n## Sub\n- [x] d\n- [ ] e\n- [ ] f\n"

    @Test fun progress() {
        val all = Progress.count(plan)
        assertEquals(2, all.done)
        assertEquals(5, all.total)
        assertEquals(40, all.pct)
        assertEquals("▰▰▰▰▱▱▱▱▱▱ 2/5 (40%)", Progress.line(all))
        assertEquals("▱▱▱▱▱▱▱▱▱▱ 0/0 (0%)", Progress.line(Progress.P(0, 0)))
        assertEquals(4 to 9, Progress.section(plan, 6))
        assertEquals(0 to 9, Progress.section(plan, 2))
        assertEquals(0 to 3, Progress.section("a\nb\nc", 1))
        assertEquals(2 to 4, Progress.section("# A\nx\n## B\ny\n# C\nz", 3))
        val skip = Progress.count("```\n- [ ] x\n```\n- [x] y\n")
        assertEquals(1, skip.total)
        val ins = run(Vault(), "progress_insert", mapOf("part" to "note"), path = "P.md", text = plan, s = 0) as Out.Edit
        assertTrue(ins.text.startsWith("▰▰▰▰▱▱▱▱▱▱ 2/5 (40%)# Plan"))
        val at = plan.indexOf("- [ ] e")
        val sec = run(Vault(), "progress_insert", mapOf("part" to "section"), path = "P.md", text = plan, s = at) as Out.Edit
        assertEquals(plan.substring(0, at) + "▰▰▰▱▱▱▱▱▱▱ 1/3 (33%)" + plan.substring(at), sec.text)
        assertEquals("@m_not_task", (run(Vault(), "progress_insert", mapOf("part" to "note"), path = "P.md", text = "none", s = 0) as Out.Fail).text)
    }

    @Test fun progressReport() {
        val v = Vault()
        v.put("A.md", "- [x] a\n- [x] b\n- [ ] c\n- [ ] d\n")
        v.put("B.md", "- [x] only\n")
        v.put("C.md", "no tasks")
        val r = (run(v, "progress_report") as Out.Show).report
        assertEquals(RB.H("▰▰▰▰▰▰▱▱▱▱ 3/5 (60%)"), r.blocks[0])
        val t = r.blocks[1] as RB.T
        assertEquals(listOf("@t_col_note", "@t_col_done", "@t_col_total", "@t_col_pct", "@t_col_bar"), t.cols)
        assertEquals(listOf(
            listOf("A", "2", "4", "50%", "▰▰▰▰▰▱▱▱▱▱"),
            listOf("B", "1", "1", "100%", "▰▰▰▰▰▰▰▰▰▰"),
        ), t.rows)
        assertEquals("@m_progress_none", (run(Vault(), "progress_report") as Out.Fail).text)
    }

    private val table = "Intro\n\n| Item | Qty | Price |\n|---|---:|---:|\n| a | 2 | 1,5 |\n| b | 3 | 2.5 |\n| c | x | 10% |\n\nAfter\n"

    private fun lastRow(t: String): List<String> = t.trimEnd().split("\n").filter { it.startsWith("|") }.last().split("|").map { it.trim() }.filter { it.isNotEmpty() }

    @Test fun tableTotal() {
        val pos = table.indexOf("| Item")
        fun total(op: String, text: String = table, s: Int = pos) = run(Vault(), "table_total", mapOf("op" to op), path = "T.md", text = text, s = s)
        assertEquals(listOf("Σ", "5", "14"), lastRow((total("sum") as Out.Edit).text))
        assertEquals(listOf("μ", "2.5", "4.666667"), lastRow((total("avg") as Out.Edit).text))
        assertEquals(listOf("min", "2", "1.5"), lastRow((total("min") as Out.Edit).text))
        assertEquals(listOf("max", "3", "10"), lastRow((total("max") as Out.Edit).text))
        assertEquals(listOf("n", "3", "3"), lastRow((total("count") as Out.Edit).text))
        val once = (total("sum") as Out.Edit).text
        assertTrue(once.endsWith("\n\nAfter\n"))
        // a doua oară înlocuiește rândul, nu adaugă altul
        val twice = (total("sum", once, once.indexOf("| Item")) as Out.Edit).text
        assertEquals(once, twice)
        assertEquals(1, twice.split("\n").count { it.startsWith("| Σ") })
        assertEquals("@m_no_table", (total("sum", s = 0) as Out.Fail).text)
    }

    @Test fun registry() {
        for (id in listOf("replace_note", "replace_preview", "replace_vault", "diff_notes", "srs_export", "emoji_replace", "emoji_insert", "urls_report", "progress_insert", "progress_report", "table_total"))
            assertTrue(id, Commands.find(id) != null)
        for (o in listOf("replace", "note_diff", "srs_export", "emoji", "urls", "task_progress")) assertTrue(o, Opts.byId.containsKey(o) && Commands.all.any { it.opt == o })
        assertTrue(Commands.available(Options(mapOf("replace" to false)), true).none { it.id.startsWith("replace_") })
        assertEquals(295, Commands.all.size)
    }
}
