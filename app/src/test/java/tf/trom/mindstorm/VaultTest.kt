package tf.trom.mindstorm

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import tf.trom.mindstorm.core.Importance
import tf.trom.mindstorm.core.Kind
import tf.trom.mindstorm.core.Note
import tf.trom.mindstorm.core.Participant
import tf.trom.mindstorm.core.Session
import tf.trom.mindstorm.core.vault.Canvas
import tf.trom.mindstorm.core.vault.CanvasIo
import tf.trom.mindstorm.core.vault.Cards
import tf.trom.mindstorm.core.vault.Dates
import tf.trom.mindstorm.core.vault.Html
import tf.trom.mindstorm.core.vault.Kanban
import tf.trom.mindstorm.core.vault.LineOps
import tf.trom.mindstorm.core.vault.MeetingNote
import tf.trom.mindstorm.core.vault.Md
import tf.trom.mindstorm.core.vault.Outline
import tf.trom.mindstorm.core.vault.Query
import tf.trom.mindstorm.core.vault.Sched
import tf.trom.mindstorm.core.vault.Vault
import tf.trom.mindstorm.core.vault.VaultStore
import java.io.File

class VaultTest {
    private fun vault(): Vault = Vault().apply {
        put("Alpha.md", "---\ntags: [project, work/big]\nstatus: activ\ndue: 2026-12-30\naliases: [A1]\n---\n# Alpha\nSee [[Beta]] and [[Gamma#Part|g]].\n- [ ] do it 📅 2026-12-20\n- [x] done\n")
        put("Notes/Beta.md", "# Beta\nBack to [[Alpha]] #idea\nText about Alpha without link. ^blk1\n")
        put("Notes/Gamma.md", "# Gamma\n## Part\nhello world\n## Other\nbye\n![[Beta]]\n")
        put("Solo.md", "Lonely note with `[[NotALink]]` and #123 and #ok-tag\n")
        put("Proj/Two.md", "---\nstatus: gata\ndue: 2026-01-05\ntags: project\n---\nlinks [A1] [[A1]] [[Missing]]\n")
    }

    @Test fun parsesFrontmatterLinksTagsTasks() {
        val p = Md.parse(vault().text("Alpha.md")!!)
        assertEquals("activ", p.props["status"])
        assertEquals(listOf("project", "work/big"), p.props["tags"])
        assertEquals(listOf("Beta", "Gamma"), p.links.map { it.target })
        assertEquals("Part", p.links[1].heading)
        assertEquals("g", p.links[1].alias)
        assertEquals(setOf("project", "work/big"), p.tags)
        assertEquals(2, p.tasks.size)
        assertEquals("2026-12-20", p.tasks[0].due)
        assertTrue(p.tasks[1].done)
    }

    @Test fun codeCommentsAndNumbersAreNotTagsOrLinks() {
        val v = vault()
        assertEquals(setOf("ok-tag"), v.info("Solo.md")!!.tags)
        assertTrue(v.info("Solo.md")!!.links.isEmpty())
        val c = Md.parse("a %% [[hidden]] #hid %% b\n```\n[[code]] #code\n```\n[[shown]]")
        assertEquals(listOf("shown"), c.links.map { it.target })
        assertTrue(c.tags.isEmpty())
    }

    @Test fun resolvesNamesPathsAndAliases() {
        val v = vault()
        assertEquals("Notes/Beta.md", v.resolve("Beta"))
        assertEquals("Notes/Beta.md", v.resolve("beta"))
        assertEquals("Notes/Beta.md", v.resolve("Notes/Beta"))
        assertEquals("Alpha.md", v.resolve("A1"))
        assertNull(v.resolve("Nope"))
    }

    @Test fun backlinksUnlinkedOrphansUnresolved() {
        val v = vault()
        assertEquals(listOf("Notes/Beta.md", "Proj/Two.md"), v.backlinks("Alpha.md").map { it.from })
        assertEquals(listOf("Alpha.md", "Notes/Gamma.md"), v.backlinks("Notes/Beta.md").map { it.from })
        assertEquals(listOf("Solo.md"), v.orphans())
        assertEquals(mapOf("Missing" to listOf("Proj/Two.md")), v.unresolved())

        v.put("Free.md", "Mentions Gamma only in plain text")
        assertEquals(listOf("Free.md"), v.unlinkedMentions("Notes/Gamma.md"))
    }

    @Test fun graphAndLocalGraph() {
        val v = vault()
        val g = v.graph()
        assertTrue(g.edges.any { it.from == "Alpha.md" && it.to == "Notes/Beta.md" })
        val l = v.localGraph("Notes/Gamma.md", 1)
        assertTrue("Alpha.md" in l.nodes && "Notes/Beta.md" in l.nodes && "Solo.md" !in l.nodes)
    }

    @Test fun tagsNestedAndCounts() {
        val v = vault()
        assertEquals(2, v.tagCounts()["project"])
        assertEquals(1, v.tagCounts()["work"])
        assertEquals(listOf("Alpha.md"), v.withTag("#work"))
    }

    @Test fun searchOperators() {
        val v = vault()
        assertEquals(listOf("Alpha.md"), v.search("tag:#work").map { it.path })
        assertEquals(listOf("Notes/Gamma.md"), v.search("hello").map { it.path })
        assertTrue(v.search("hello -world").isNotEmpty() == false)
        assertEquals(setOf("Notes/Gamma.md", "Notes/Beta.md"), v.search("path:Notes (hello OR idea)").map { it.path }.toSet())
        assertTrue(v.search("hello -world").isEmpty())
        assertEquals(listOf("Alpha.md"), v.search("task-todo:do").map { it.path })
        assertEquals(listOf("Alpha.md"), v.search("prop:status=activ").map { it.path })
        assertEquals(listOf("Notes/Gamma.md"), v.search("/wor.d/").map { it.path })
        assertEquals(listOf("Notes/Gamma.md"), v.search("\"hello world\"").map { it.path })
    }

    @Test fun renameRewritesLinks() {
        val v = vault()
        val n = v.rename("Notes/Beta.md", "Notes/Delta.md")
        assertEquals(2, n)
        assertTrue(v.text("Alpha.md")!!.contains("[[Delta]]"))
        assertTrue(v.text("Notes/Gamma.md")!!.contains("![[Delta]]"))
        assertEquals("Notes/Delta.md", v.resolve("Delta"))
        assertEquals(setOf("Missing"), v.unresolved().keys)
    }

    @Test fun dailyAndTemplates() {
        val v = Vault()
        val p = v.ensureDaily("2026-12-19")
        assertEquals("Daily/2026-12-19.md", p)
        assertTrue(v.text(p)!!.startsWith("# 2026-12-19"))
        assertEquals("2027-01-01", Dates.shift("2026-12-31", 1))
        assertEquals("2024-02-29", Dates.shift("2024-03-01", -1))
        assertEquals("a 2026-12-18 b", v.applyTemplate("a {{yesterday}} b", "t", "2026-12-19"))
    }

    @Test fun createMissingNotes() {
        val v = vault()
        assertEquals(listOf("Missing.md"), v.createMissing())
        assertTrue(v.unresolved().isEmpty())
    }

    @Test fun sectionsBlocksEmbeds() {
        val v = vault()
        assertEquals("## Part\nhello world", v.section("Notes/Gamma.md", "part"))
        assertEquals("Text about Alpha without link.", v.block("Notes/Beta.md", "blk1")!!.lines().last())
    }

    @Test fun queries() {
        val v = vault()
        assertEquals(listOf("Alpha.md", "Proj/Two.md"), Query.run(v, "list from #project sort due desc").paths)
        val t = Query.run(v, "table file.name, status from #project where status = \"activ\"")
        assertEquals(listOf(listOf("Alpha", "activ")), t.rows)
        assertEquals(listOf("Proj/Two.md"), Query.run(v, "list where due < \"2026-06-01\"").paths)
        assertEquals(listOf("Alpha.md"), Query.run(v, "list from #project limit 1").paths)
        assertEquals(listOf("Notes/Beta.md", "Notes/Gamma.md"), Query.run(v, "list from \"Notes\"").paths)
        assertEquals(1, Query.run(v, "tasks from #project where not done").rows.size)
        assertEquals(listOf("Alpha.md", "Notes/Gamma.md"), Query.run(v, "list from [[Beta]]").paths)
    }

    @Test fun canvasRoundTrip() {
        val c = CanvasIo.parse("""{"nodes":[{"id":"a","type":"text","x":0,"y":0,"width":100,"height":50,"text":"hi"},{"id":"b","type":"file","x":200,"y":0,"width":100,"height":50,"file":"X.md"}],"edges":[{"id":"e","fromNode":"a","toNode":"b","label":"l"}]}""")
        assertEquals(2, c.nodes.size)
        val again = CanvasIo.parse(CanvasIo.write(c))
        assertEquals(c, again)
        val g = CanvasIo.fromGraph(vault().localGraph("Alpha.md"), "Alpha.md")
        assertTrue(g.nodes.size >= 2 && g.edges.isNotEmpty())
    }

    @Test fun kanbanMoves() {
        val cols = Kanban.parse("## Todo\n- a\n- b\n## Done\n- c\n")
        assertEquals(listOf("Todo", "Done"), cols.map { it.name })
        val m = Kanban.move(cols, 0, 0, 1, 0)
        assertEquals(listOf("b"), m[0].cards)
        assertEquals(listOf("a", "c"), m[1].cards)
        assertEquals(m, Kanban.parse(Kanban.write(m)).map { it })
    }

    @Test fun outlinerOps() {
        val b = Outline.parse("- one\n  - child\n- two ^t2\n")
        assertEquals(listOf(0, 1, 0), b.map { it.depth })
        assertEquals("t2", b[2].id)
        val m = Outline.move(b, 0, +1)
        assertEquals("two", m[0].text)
        assertEquals(listOf("two", "one", "child"), m.map { it.text })
        val ind = Outline.indent(b, 2)
        assertEquals(1, ind[2].depth)
        assertEquals(b, Outline.parse(Outline.write(b)))
        assertEquals("TODO", Outline.cycle(null))
        assertNull(Outline.cycle("DONE"))
    }

    @Test fun cardsAndSpacedRepetition() {
        val c = Cards.extract("x.md", "Capital of France::Paris\n- The {{c1::mitochondria}} is the powerhouse\n")
        assertEquals(2, c.size)
        assertEquals("Paris", c[0].back)
        assertEquals("mitochondria", c[1].back)
        var s = Sched(0, 2.5, 0)
        s = Cards.review(s, 5); assertEquals(1, s.interval)
        s = Cards.review(s, 5); assertEquals(6, s.interval)
        s = Cards.review(s, 5); assertTrue(s.interval > 6)
        assertEquals(Sched(1, s.ease, 0), Cards.review(s, 1))
    }

    @Test fun meetingNote() {
        val s = Session(
            "s1", "Planning", "Hall", 0L, "en",
            participants = listOf(Participant("p1", "Ana")),
            notes = listOf(
                Note("1", 1000, "Ship it", "p1", Importance.IMPORTANT, Kind.DECISION),
                Note("2", 2000, "Call vendor", "p1", Importance.NONE, Kind.ACTION),
                Note("3", 3000, "Idea", null, Importance.PRINCIPLE, Kind.NOTE),
            ),
        )
        val md = MeetingNote.render(s)
        val v = Vault().apply { put(MeetingNote.path(s), md) }
        val p = v.info(MeetingNote.path(s))!!
        assertTrue("meeting" in p.tags)
        assertTrue(p.links.any { it.target == "Ana" })
        assertEquals(1, p.tasks.size)
        assertTrue(md.contains("## Decisions"))
    }

    @Test fun htmlRenderEscapesAndLinks() {
        val v = vault()
        val h = Html.render("# T <b>\n**bold** [[Beta]] [[Nope]] ==hi== #tag\n> [!note] Hello\n> body\n- [x] done\n```\n<x>\n```", v, "Alpha.md")
        assertTrue(h.contains("&lt;b&gt;"))
        assertTrue(h.contains("<strong>bold</strong>"))
        assertTrue(h.contains("class=\"wl\" href=\"Beta.html\""))
        assertTrue(h.contains("wl missing"))
        assertTrue(h.contains("<mark>hi</mark>"))
        assertTrue(h.contains("callout note"))
        assertTrue(h.contains("checked"))
        assertTrue(h.contains("&lt;x&gt;"))
        assertFalse(h.contains("<x>"))
        assertTrue(Html.site(v).containsKey("index.html"))
    }

    @Test fun storeIsSafeAndZipRoundTrips() {
        val dir = File.createTempFile("vault", "").also { it.delete(); it.mkdirs() }
        VaultStore.save(dir, "a/b.md", "# B")
        assertEquals(listOf("a/b.md"), VaultStore.load(dir).paths)
        for (bad in listOf("../x.md", "/etc/x.md", "a/../../x.md")) {
            var thrown = false
            try { VaultStore.save(dir, bad, "x") } catch (e: IllegalArgumentException) { thrown = true }
            assertTrue(bad, thrown)
        }
        val z = VaultStore.zip(VaultStore.load(dir))
        assertEquals(listOf("a/b.md"), VaultStore.unzip(z).paths)
        dir.deleteRecursively()
    }

    @Test fun lineOpsIndentMoveTodo() {
        val txt = "- one\n  - child\n- two\n- three"
        assertEquals("- one\n  - child\n  - two\n- three", LineOps.indent(txt, 2).first)
        assertEquals(txt, LineOps.indent(txt, 0).first)
        assertEquals("- one\n- child\n- two\n- three", LineOps.outdent(txt, 1).first)
        val up = LineOps.move(txt, 2, -1)
        assertEquals("- two\n- one\n  - child\n- three", up.first)
        assertEquals(0, up.second)
        val down = LineOps.move(txt, 0, +1)
        assertEquals("- two\n- one\n  - child\n- three", down.first)
        assertEquals(1, down.second)
        assertEquals(txt, LineOps.move(txt, 3, +1).first)
        assertEquals("- TODO one", LineOps.cycleTodo("- one", 0).first)
        assertEquals("- DOING one", LineOps.cycleTodo("- TODO one", 0).first)
        assertEquals("- DONE one", LineOps.cycleTodo("- DOING one", 0).first)
        assertEquals("- one", LineOps.cycleTodo("- DONE one", 0).first)
        assertEquals(2, LineOps.lineAt("a\nb\nc", 4))
        assertEquals(4, LineOps.offsetOf("a\nb\nc", 2))
    }

    @Test fun kanbanRewriteKeepsHeader() {
        val txt = "---\nkanban-plugin: board\n---\n\n# My board\n\n## Todo\n- a\n## Done\n- b\n"
        assertTrue(Kanban.isBoard(txt))
        val cols = Kanban.move(Kanban.parse(txt), 0, 0, 1, 0)
        val out = Kanban.rewrite(txt, cols)
        assertTrue(out.startsWith("---\nkanban-plugin: board\n---\n\n# My board"))
        assertEquals(cols, Kanban.parse(out))
        assertTrue(Kanban.isBoard(Kanban.TEMPLATE))
        assertEquals(listOf("To do", "Doing", "Done"), Kanban.parse(Kanban.TEMPLATE).map { it.name })
    }
}
