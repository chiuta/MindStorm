package tf.trom.mindstorm

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import tf.trom.mindstorm.core.vault.Commands
import tf.trom.mindstorm.core.vault.Ctx
import tf.trom.mindstorm.core.vault.DateX
import tf.trom.mindstorm.core.vault.Fmt
import tf.trom.mindstorm.core.vault.Hooks
import tf.trom.mindstorm.core.vault.Options
import tf.trom.mindstorm.core.vault.Out
import tf.trom.mindstorm.core.vault.Props
import tf.trom.mindstorm.core.vault.Snip
import tf.trom.mindstorm.core.vault.Tables
import tf.trom.mindstorm.core.vault.TextOps
import tf.trom.mindstorm.core.vault.Vault

class EditTest {
    private val today = "2026-12-19"

    @Test fun dateMath() {
        assertEquals(0, DateX.epochDay(1970, 1, 1))
        val c = DateX.civil(DateX.epochDay(2026, 12, 19))
        assertEquals(listOf(2026, 12, 19), listOf(c.y, c.m, c.d))
        assertEquals(6, DateX.weekday(today))          // sâmbătă
        assertEquals(2026 to 51, DateX.isoWeek(today))
        assertEquals(2026 to 53, DateX.isoWeek("2027-01-01"))
        assertEquals(2025 to 1, DateX.isoWeek("2024-12-30"))
        assertEquals("2026-02-28", DateX.addMonths("2026-01-31", 1))
        assertEquals("2027-01-02", DateX.addDays(today, 14))
        assertNull(DateX.parse("2026-02-30"))
        assertEquals(4, DateX.quarter(today))
    }

    @Test fun dateFormat() {
        assertEquals("Saturday, 19 December 2026", DateX.format(today, "dddd, D MMMM YYYY"))
        assertEquals("sâmbătă, 19 decembrie 2026", DateX.format(today, "dddd, D MMMM YYYY", lang = "ro"))
        assertEquals("2026-W51", DateX.format(today, "YYYY-[W]ww"))
        assertEquals("2026-Q4", DateX.format(today, "YYYY-[Q]Q"))
        assertEquals("19.12.26 09:05", DateX.format(today, "DD.MM.YY HH:mm", "09:05"))
        assertEquals("19th", DateX.format(today, "Do"))
        assertEquals("3:07 PM", DateX.format(today, "h:mm A", "15:07"))
    }

    @Test fun naturalDates() {
        val n = { p: String -> DateX.natural(p, today) }
        assertEquals("2026-12-20", n("tomorrow")); assertEquals("2026-12-20", n("mâine"))
        assertEquals("2026-12-18", n("yesterday")); assertEquals("2026-12-18", n("ieri"))
        assertEquals("2026-12-25", n("next friday")); assertEquals("2026-12-25", n("vineri"))
        assertEquals("2026-12-14", n("last monday")); assertEquals("2026-12-21", n("luni"))
        assertEquals("2026-12-22", n("in 3 days")); assertEquals("2026-12-21", n("peste 2 zile"))
        assertEquals("2027-01-02", n("+2w")); assertEquals("2026-12-12", n("-1w"))
        assertEquals("2026-12-31", n("end of month")); assertEquals("2026-12-31", n("sfârșitul anului"))
        assertEquals("2026-12-25", n("25.12.2026")); assertEquals("2026-12-12", n("1 week ago"))
        assertEquals("2026-12-25", n("vineri viitoare"))
        assertNull(n("blah"))
    }

    @Test fun wrapAndToggle() {
        assertEquals("a **bold** b", Fmt.wrap("a bold b", 2, 6, "**").text)
        assertEquals("a bold b", Fmt.wrap("a **bold** b", 4, 8, "**").text)        // în afara semnelor
        assertEquals("a bold b", Fmt.wrap("a **bold** b", 2, 10, "**").text)       // cu semnele selectate
        val e = Fmt.wrap("ab", 1, 1, "*")
        assertEquals("a**b", e.text); assertEquals(2, e.s)
        assertEquals("***x***", Fmt.wrap("**x**", 0, 5, "*").text)               // italic peste bold
        assertEquals("# T", Fmt.setHeading("T", 0, 1, 1).text)
        assertEquals("## T", Fmt.shiftHeading("# T", 0, 3, 1).text)
        assertEquals("T", Fmt.setHeading("### T", 0, 5, 0).text)
    }

    @Test fun lists() {
        assertEquals("- a\n- b", Fmt.toggleList("a\nb", 0, 3, "bullet").text)
        assertEquals("a\nb", Fmt.toggleList("- a\n- b", 0, 7, "bullet").text)
        assertEquals("1. a\n2. b", Fmt.toggleList("- a\n- b", 0, 7, "number").text)
        assertEquals("- [ ] a\n\n- [ ] b", Fmt.toggleList("a\n\nb", 0, 4, "check").text)
        assertEquals("> a\n> b", Fmt.toggleQuote("a\nb", 0, 3).text)
        assertEquals("a\nb", Fmt.toggleQuote("> a\n> b", 0, 7).text)
    }

    @Test fun calloutTocNumbers() {
        assertEquals("> [!tip]- Idee\n> text", Fmt.callout("text", 0, 4, "tip", "Idee", "-").text)
        assertEquals("text", Fmt.unCallout("> [!tip]- Idee\n> text", 0, 21).text)
        val t = "# Titlu\n\n## A\n\n### A1\n\n## B\n"
        val toc = Fmt.toc(t, 0, 3, "wiki")!!
        assertTrue(toc.text.startsWith("<!-- toc -->\n- [[#A]]\n  - [[#A1]]\n- [[#B]]\n<!-- /toc -->\n"))
        val again = Fmt.toc(toc.text, 0, 2, "wiki")!!                           // actualizează blocul existent
        assertTrue(again.text.contains("- [[#A]]\n- [[#B]]\n<!-- /toc -->") && !again.text.contains("A1]]"))
        assertEquals("- [A](#a)", Fmt.toc("# T\n## A\n", 0, 3, "md")!!.text.lines()[1])
        assertNull(Fmt.toc("fără titluri", 0))
        assertEquals("# Titlu\n\n## 1 A\n\n### 1.1 A1\n\n## 2 B\n", Fmt.numberHeadings(t))
        assertEquals(t, Fmt.numberHeadings(Fmt.numberHeadings(t), true))
        assertEquals(Fmt.numberHeadings(t), Fmt.numberHeadings(Fmt.numberHeadings(t)))
    }

    @Test fun footnotes() {
        val e = Fmt.footnoteNew("Text aici.", 4, 4)
        assertEquals("Text[^1] aici.\n\n[^1]: ", e.text)
        val e2 = Fmt.footnoteNew(e.text + "nota", 0, 0)
        assertTrue(e2.text.endsWith("[^1]: nota\n[^2]: "))
        val t = "A[^b] și B[^a].\n\n[^a]: Prima\n[^b]: A doua\n"
        assertEquals("A[^1] și B[^2].\n\n[^1]: A doua\n[^2]: Prima\n", Fmt.footnotesRenumber(t))
        assertEquals("X[^1] y.\n\n[^1]: nota\n", Fmt.inlineFootnotes("X^[nota] y."))
    }

    @Test fun linkConversion() {
        assertEquals("[alias](Nota.md) și [Alta](Alta.md#Cap)", Fmt.wikiToMd("[[Nota|alias]] și [[Alta#Cap]]"))
        assertEquals("[a b](a%20b.md)", Fmt.wikiToMd("[[a b]]"))
        assertEquals("[[Nota|text]] [[Alta#Cap]] [x](https://x.ro)", Fmt.mdToWiki("[text](Nota.md) [Alta](Alta.md#Cap) [x](https://x.ro)"))
        assertEquals("`[[cod]]` [[x]]", Fmt.wikiToMd("`[[cod]]` [[x]]").replace("[x](x.md)", "[[x]]"))
        assertEquals("vezi [example.com](https://example.com/a) și [gata](https://x.ro)", Fmt.linkUrls("vezi https://example.com/a și [gata](https://x.ro)"))
    }

    @Test fun tables() {
        val raw = "| a | b |\n|--|--|\n| 1 | 22 |\n"
        val f = Tables.format(raw, 0)!!
        assertEquals("| a   | b   |\n| --- | --- |\n| 1   | 22  |\n", f.text)
        val add = Tables.addRow(f.text, 0)!!
        assertEquals(4, add.text.trimEnd('\n').split("\n").size)
        val col = Tables.addCol(f.text, 2)!!                                    // cursor în prima coloană
        assertTrue(col.text.startsWith("| a   |     | b   |"))
        val del = Tables.delCol(f.text, 2)!!
        assertTrue(del.text.startsWith("| b   |"))
        val unsorted = "| n | v |\n|---|---|\n| b | 10 |\n| a | 2 |\n"
        assertTrue(Tables.sort(unsorted, 0, 1, false)!!.text.lines()[2].contains("| a"))
        assertTrue(Tables.sort(unsorted, 0, 1, true)!!.text.lines()[2].contains("| b"))
        assertEquals("| x   | y   |\n| --- | --- |\n| 1   | 2   |\n", Tables.fromCsv("x,y\n1,2\n"))
        assertEquals("x,y\n1,2\n", Tables.toCsv(Tables.fromCsv("x;y\n1;2")!!, 0))
        assertNull(Tables.format("fără tabel", 0))
        val tr = Tables.transpose(f.text, 0)!!
        assertTrue(tr.text.startsWith("| a   | 1   |"))
        assertTrue(Tables.empty(2, 2).startsWith("|     |     |\n| --- | --- |"))
        val right = Tables.setAlign(f.text, 0, 'r')!!
        assertTrue(right.text.lines()[1].startsWith("| --: |"))
    }

    @Test fun lineTools() {
        assertEquals("a2\na10\nB", TextOps.sortLines("B\na10\na2", 0, 8).text)
        assertEquals("a\nb", TextOps.uniqueLines("a\nb\na", 0, 5).text)
        assertEquals("c\nb\na", TextOps.reverseLines("a\nb\nc", 0, 5).text)
        assertEquals("a b c", TextOps.joinLines("a\nb\nc", 0, 5).text)
        assertEquals("Una.\nDoua!", TextOps.splitSentences("Una. Doua!", 0, 10).text)
        assertEquals("x\nx", TextOps.duplicateLine("x", 0, 1).text)
        assertEquals("a\nc", TextOps.deleteLine("a\nb\nc", 2, 2).text)
        assertEquals("ABC def", TextOps.changeCase("abc def", 0, 3, "upper").text)
        assertEquals("Hello World", TextOps.changeCase("hello world", 0, 11, "title").text)
        assertEquals("Hello world. Next one", TextOps.changeCase("HELLO WORLD. NEXT ONE", 0, 21, "sentence").text)
        assertEquals("ABC", TextOps.changeCase("abc", 1, 1, "upper").text)           // cuvântul de la cursor
        assertTrue(TextOps.natCmp("a2", "a10") < 0 && TextOps.natCmp("A", "a") == 0)
    }

    @Test fun reflow() {
        assertEquals("aaa bbb\nccc", TextOps.reflow("aaa\nbbb ccc", 8))
        assertEquals("aaa bbb ccc", TextOps.reflow("aaa\nbbb\nccc", null))
        assertEquals("- aaa bbb\n  ccc", TextOps.reflow("- aaa bbb ccc", 9))
        assertEquals("# Titlu lung care nu se rupe\n\n```\ncod   cod\n```", TextOps.reflow("# Titlu lung care nu se rupe\n\n```\ncod   cod\n```", 10))
        assertEquals("> aaa bbb\n> ccc", TextOps.reflow("> aaa bbb ccc", 9))
    }

    @Test fun typography() {
        assertEquals("„Salut”, zice el… și–gata", TextOps.typography("\"Salut\", zice el... și--gata", "ro"))
        assertEquals("“Hi,” it’s `\"x\"` https://a.b/\"c", TextOps.typography("\"Hi,\" it's `\"x\"` https://a.b/\"c", "en"))
        assertEquals("\"a\" 'b' ... --", TextOps.typography("“a” ‘b’ … –", "en", true))
    }

    @Test fun lint() {
        assertEquals("# T\n\ntext\n\n- a\n- b\n\n1. x\n2. y\n3. z\n", TextOps.lint("# T\ntext  \n\n\n\n* a\n+ b\n\n1. x\n1. y\n7. z"))
        assertEquals("---\ntitle: x\n---\n\n## H\n\ntext\n", TextOps.lint("---\ntitle: x\n---\n## H\ntext\n\n\n"))
        assertEquals("```\n\n\nkeep  \n```\n", TextOps.lint("```\n\n\nkeep  \n```"))
        assertEquals("a  \nb\n", TextOps.lint("a  \nb"))
        assertEquals("---\n", TextOps.lint("---"))
    }

    @Test fun snippets() {
        val (t, c) = Snip.expand("# {{title}}\n{{date}} {{date:+1d:DD/MM}} {{weekday}} {{time}}\n{{cursor}}fin {{selection}}{{nope}}", "Nota", today, "10:30", "en", "SEL")
        assertEquals("# Nota\n2026-12-19 20/12 Saturday 10:30\nfin SEL{{nope}}", t)
        assertEquals("# Nota\n2026-12-19 20/12 Saturday 10:30\n".length, c)
        assertEquals("19 Dec", Snip.expand("{{date:D MMM}}", "x", today).first)
    }

    @Test fun props() {
        assertEquals("---\nstatus: activ\n---\ntext", Props.set("text", "status", "activ"))
        assertEquals("---\na: 1\nstatus: gata\n---\ntext", Props.set("---\na: 1\nstatus: nou\n---\ntext", "status", "gata"))
        assertEquals("---\na: 1\nb: 2\n---\ntext", Props.set("---\na: 1\n---\ntext", "b", "2"))
        assertEquals("---\na: 1\n---\ntext", Props.remove("---\na: 1\nb: 2\n---\ntext", "b"))
        assertEquals("---\na: 1\n---\ntext", Props.remove("---\na: 1\ntags:\n  - x\n  - y\n---\ntext", "tags"))
        assertEquals("---\nname: 1\n---\n", Props.rename("---\na: 1\n---\n", "a", "name"))
        val t = Props.addItem("x", "tags", "alfa")
        assertEquals("---\ntags: [alfa]\n---\nx", t)
        assertEquals("---\ntags: [alfa, beta]\n---\nx", Props.addItem(t, "tags", "beta"))
        assertEquals(t, Props.addItem(t, "tags", "ALFA"))
        assertEquals("x", Props.removeItem(t, "tags", "alfa"))
        assertEquals("\"a: b\"", Props.scalar("a: b"))
        assertEquals("2026-12-19", Props.scalar("2026-12-19"))
        assertEquals("true story", Props.scalar("true story"))
        assertEquals("true", Props.scalar("true"))
        assertEquals("5", Props.scalar("5"))
    }

    @Test fun hooksAndOptions() {
        val o = Options()
        assertEquals("text", Hooks.beforeSave("a.md", "text", "text", o, today))
        o.set("modified", true); o.set("created", true)
        val n = Hooks.beforeSave("a.md", "text", null, o, today)
        assertEquals("---\ncreated: 2026-12-19\nmodified: 2026-12-19\n---\ntext", n)
        assertEquals("text", Hooks.beforeSave("a.md", "text", "text", Options(mapOf("modified" to true)), today))
        assertEquals("{}", Hooks.beforeSave("a.canvas", "{}", null, o, today))
        o.set("lint_save", true)
        assertEquals("a  \n\n\nb", Hooks.beforeSave("b.txt", "a  \n\n\nb", null, o, today))
        assertEquals("a\n\nb\n", Hooks.beforeSave("c.md", "a  \n\n\nb", "x", Options(mapOf("lint_save" to true)), today))
        val back = Options.load(o.dump())
        assertTrue(back.on("modified")); assertTrue(back.on("lint_save")); assertFalse(Options().on("modified")); assertTrue(Options().on("tables"))
    }

    @Test fun commandsRun() {
        val v = Vault()
        v.put("Snippets/Reuniune.md", "## Reuniune {{date}}\n- {{cursor}}\n")
        fun ctx(t: String, s: Int, e: Int = s) = Ctx(v, "N.md", t, s, e, today, "09:00", "en", Options())
        assertTrue(Commands.all.size > 60)
        assertEquals(Commands.all.size, Commands.all.map { it.id }.toSet().size)
        val out = Commands.run("bold", ctx("a b", 0, 1), emptyMap()) as Out.Edit
        assertEquals("**a** b", out.text)
        val tbl = Commands.run("table_new", ctx("", 0), mapOf("rows" to "1", "cols" to "2")) as Out.Edit
        assertEquals("|     |     |\n| --- | --- |\n|     |     |", tbl.text)
        val sn = Commands.run("snippet", ctx("x", 1), mapOf("name" to "Reuniune")) as Out.Edit
        assertEquals("x## Reuniune 2026-12-19\n- ", sn.text.substring(0, sn.s))
        val dt = Commands.run("date_insert", ctx("", 0), mapOf("when" to "tomorrow", "format" to "DD.MM.YYYY")) as Out.Edit
        assertEquals("20.12.2026", dt.text)
        assertTrue(Commands.run("table_format", ctx("nimic", 0), emptyMap()) is Out.Fail)
        assertTrue(Commands.run("nu_exista", ctx("", 0), emptyMap()) is Out.Fail)
        val o = Options(mapOf("tables" to false))
        assertFalse(Commands.available(o, true).any { it.id == "table_format" })
        assertFalse(Commands.available(Options(), false).any { it.needsNote })
        val csv = Commands.run("table_from_csv", Ctx(v, "N.md", "", 0, 0, today, clip = "a,b\n1,2"), emptyMap()) as Out.Edit
        assertTrue(csv.text.startsWith("| a   | b   |"))
    }
}
