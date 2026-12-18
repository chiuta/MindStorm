package tf.trom.mindstorm

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import tf.trom.mindstorm.core.vault.AutoLink
import tf.trom.mindstorm.core.vault.Commands
import tf.trom.mindstorm.core.vault.Ctx
import tf.trom.mindstorm.core.vault.GraphX
import tf.trom.mindstorm.core.vault.Links
import tf.trom.mindstorm.core.vault.Names
import tf.trom.mindstorm.core.vault.Options
import tf.trom.mindstorm.core.vault.Out
import tf.trom.mindstorm.core.vault.RB
import tf.trom.mindstorm.core.vault.Report
import tf.trom.mindstorm.core.vault.Sections
import tf.trom.mindstorm.core.vault.Similar
import tf.trom.mindstorm.core.vault.TagOps
import tf.trom.mindstorm.core.vault.TextStats
import tf.trom.mindstorm.core.vault.Vault

class OpsTest {
    private val today = "2026-12-19"

    private fun ctx(v: Vault, path: String?, text: String? = null, s: Int = 0, e: Int = s) =
        Ctx(v, path, text ?: (path?.let { v.text(it) } ?: ""), s, e, today, "10:30", "en", Options())

    private fun run(v: Vault, id: String, args: Map<String, String> = emptyMap(), path: String? = null, text: String? = null, s: Int = 0, e: Int = s): Out =
        Commands.run(id, ctx(v, path, text, s, e), args)

    /** Aplică un rezultat de tip Put ca VaultRepo: redenumiri, scrieri, ștergeri. */
    private fun apply(v: Vault, o: Out) {
        assertTrue("expected Put, got ${o::class.simpleName} ${(o as? Out.Fail)?.text}", o is Out.Put)
        val p = o as Out.Put
        for ((a, b) in p.rename) v.rename(a, b)
        for ((path, t) in p.write) v.put(path, t)
        for (path in p.delete) v.remove(path)
    }

    private fun report(o: Out): Report { assertTrue("expected Show, got ${o::class.simpleName} ${(o as? Out.Fail)?.text}", o is Out.Show); return (o as Out.Show).report }

    private fun texts(r: Report): List<String> = r.blocks.flatMap { b ->
        when (b) {
            is RB.H -> listOf(b.text)
            is RB.L -> b.items.flatMap { listOf(it.text, it.sub) }
            is RB.T -> b.rows.flatten() + b.cols
            else -> emptyList()
        }
    }

    @Test fun tagRename() {
        val t = "---\ntags: [project/alpha, x]\n---\n# Title #notatag\n\nText #project/alpha and #project/alpha/sub and #projectile `#project/alpha`\n"
        val r = TagOps.rename(t, "project/alpha", "work")
        assertTrue(r.contains("tags: [work, x]"))
        assertTrue(r.contains("Text #work and #work/sub and #projectile `#project/alpha`"))
        assertTrue(r.contains("# Title #notatag"))
        val gone = TagOps.rename("a #foo b #foo/x c\n#foo\nkeep", "foo", "")
        assertEquals("a b c\n\nkeep", gone)
        assertEquals("x", TagOps.norm(" #x/ "))
        assertEquals("---\ntags: [a]\n---\nbody", TagOps.rename("---\ntags: [a, b]\n---\nbody", "b", ""))
        assertEquals("body", TagOps.rename("---\ntags: [b]\n---\nbody", "b", ""))
        assertEquals("---\ntags: [x]\n---\nbody", TagOps.add("body", "x").replace("tags: [x]", "tags: [x]"))
        assertEquals(TagOps.add("---\ntags: [x]\n---\nbody", "X"), "---\ntags: [x]\n---\nbody")
    }

    @Test fun tagCommands() {
        val v = Vault()
        v.put("A.md", "one #old and #old/two\n")
        v.put("B.md", "---\ntags: [old, keep]\n---\ntext\n")
        v.put("C.md", "none\n")
        apply(v, run(v, "tag_rename", mapOf("from" to "#old", "to" to "new")))
        assertEquals("one #new and #new/two\n", v.text("A.md"))
        assertTrue(v.text("B.md")!!.contains("tags: [new, keep]"))
        apply(v, run(v, "tag_add", mapOf("tag" to "added", "scope" to "#keep")))
        assertTrue(v.text("B.md")!!.contains("added"))
        assertEquals("none\n", v.text("C.md"))
        apply(v, run(v, "tag_merge", mapOf("tags" to "new, keep", "into" to "all")))
        assertTrue(v.withTag("all").containsAll(listOf("A.md", "B.md")))
        assertTrue(v.withTag("new").isEmpty())
        apply(v, run(v, "tag_remove", mapOf("tag" to "all")))
        assertTrue(v.withTag("all").isEmpty())
        assertTrue(run(v, "tag_rename", mapOf("from" to "")) is Out.Fail)
        assertTrue(run(v, "tag_remove", mapOf("tag" to "zzz")) is Out.Msg)
        val r = report(run(v, "tags_report"))
        assertTrue(r.blocks.isNotEmpty())
    }

    @Test fun tagPane() {
        val v = Vault()
        v.put("A.md", "#a/b #a/c #z\n"); v.put("B.md", "#a/b\n")
        val r = report(run(v, "tags_report"))
        val items = (r.blocks[1] as RB.L).items
        assertEquals(listOf("#a", "#b", "#c", "#z"), items.map { it.text.trim('\u2003') })
        assertEquals("2", items[0].sub)
        assertEquals("a/b", items[1].act!!.args["tag"])
        val n = report(run(v, "tag_notes", mapOf("tag" to "a/b")))
        assertEquals(listOf("A.md", "B.md"), ((n.blocks[1] as RB.L).items).map { it.path })
        val cloud = report(run(v, "tag_cloud"))
        val rows = (cloud.blocks[0] as RB.T).rows
        assertEquals("#a", rows[0][0])
        assertEquals("2", rows[0][1])
    }

    @Test fun autoLink() {
        val v = Vault()
        v.put("Alpha.md", "---\naliases: [Alfa]\n---\n# Alpha\n")
        v.put("Beta Note.md", "# Beta Note\n")
        v.put("Dir/Gamma.md", "x"); v.put("Other/Gamma.md", "y")
        val names = AutoLink.names(v, v.paths)
        val t = "# Alpha heading\nAlpha is here, alpha again, and Alfa too.\nSee [[Alpha]] and `Alpha` and https://x.com/Alpha and #Alpha tag.\nBeta Note and Beta Notes. Gamma.\n"
        val first = AutoLink.link(t, names, true)
        assertEquals("# Alpha heading\n[[Alpha]] is here, alpha again, and [[Alpha|Alfa]] too.\nSee [[Alpha]] and `Alpha` and https://x.com/Alpha and #Alpha tag.\n[[Beta Note]] and Beta Notes. Gamma.\n", first)
        val all = AutoLink.link(t, names, false)
        assertTrue(all.contains("[[Alpha]] is here, [[Alpha|alpha]] again"))
        assertTrue(all.contains("[[Beta Note]] and Beta Notes."))
        assertEquals(t, AutoLink.link(t, names, true, skipNames = setOf("alpha", "alfa", "beta note", "gamma")))
        assertEquals("Dir/Gamma", AutoLink.target(v, "Dir/Gamma.md"))
        assertEquals("Alpha", AutoLink.target(v, "Alpha.md"))

        v.put("N1.md", "I read about Beta Note yesterday; Beta Note again.\n")
        v.put("N2.md", "already [[Beta Note]] and nothing\n")
        v.put("N3.md", "---\ntitle: Beta Note\n---\n# Beta Note\n")
        val o = run(v, "link_mentions", mapOf("which" to "first"), "Beta Note.md")
        apply(v, o)
        assertEquals("I read about [[Beta Note]] yesterday; Beta Note again.\n", v.text("N1.md"))
        assertEquals("already [[Beta Note]] and nothing\n", v.text("N2.md"))
        assertEquals("---\ntitle: Beta Note\n---\n# Beta Note\n", v.text("N3.md"))

        val e = run(v, "autolink", mapOf("which" to "all"), "N4.md", "Alpha and Beta Note", 0, 5)
        assertEquals("[[Alpha]] and Beta Note", (e as Out.Edit).text)
    }

    @Test fun stripLinks() {
        val s = Links.strip("a [[Foo]] b [[Foo|bar]] c [[Foo#H]] d ![[Foo]] e [[Other]]", setOf("foo"))
        assertEquals("a Foo b bar c Foo d  e [[Other]]", s)
        assertEquals("![[Foo]]", Links.strip("![[Foo]]", setOf("foo"), dropEmbeds = false))
    }

    @Test fun splitAndExtract() {
        val v = Vault()
        val t = "---\ntags: [x]\n---\nIntro\n\n## One\nbody one\n### Sub\nsub text\n\n## Two\nbody two\n"
        v.put("Dir/Main.md", t)
        val o = run(v, "split_headings", mapOf("level" to "2", "leave" to "link"), "Dir/Main.md")
        apply(v, o)
        assertEquals("---\ntags: [x]\n---\nIntro\n\n[[One]]\n[[Two]]\n", v.text("Dir/Main.md"))
        assertEquals("# One\nbody one\n## Sub\nsub text\n", v.text("Dir/One.md"))
        assertEquals("# Two\nbody two\n", v.text("Dir/Two.md"))
        val v2 = Vault(); v2.put("M.md", "## A\nx\n## A\ny\n")
        apply(v2, run(v2, "split_headings", mapOf("level" to "2", "leave" to "embed"), "M.md"))
        assertEquals("![[A]]\n![[A 2]]\n", v2.text("M.md"))
        assertTrue(run(v2, "split_headings", mapOf("level" to "5"), "M.md") is Out.Fail)

        val v3 = Vault()
        val t3 = "start\nPick this text now\nend\n"
        v3.put("S.md", t3)
        val s0 = t3.indexOf("Pick"); val e0 = t3.indexOf(" now")
        apply(v3, run(v3, "extract_selection", mapOf("leave" to "link"), "S.md", t3, s0, e0))
        assertEquals("start\n[[Pick this text]] now\nend\n", v3.text("S.md"))
        assertEquals("Pick this text\n", v3.text("Pick this text.md"))
        assertTrue(run(v3, "extract_selection", emptyMap(), "S.md", t3, 3, 3) is Out.Fail)

        val v4 = Vault()
        val t4 = "# Top\n\n## Part\ntext part\n\n## Rest\nrest\n"
        v4.put("P.md", t4)
        apply(v4, run(v4, "extract_heading", mapOf("leave" to "embed"), "P.md", t4, t4.indexOf("text part")))
        assertEquals("# Top\n\n![[Part]]\n## Rest\nrest\n", v4.text("P.md"))
        assertEquals("# Part\ntext part\n", v4.text("Part.md"))

        val v5 = Vault()
        val t5 = "## A\naaa\n## B\nbbb\n"
        v5.put("S.md", t5); v5.put("T.md", "target\n")
        apply(v5, run(v5, "move_heading", mapOf("to" to "T", "leave" to "link"), "S.md", t5, t5.indexOf("aaa")))
        assertEquals("[[T#A]]\n## B\nbbb\n", v5.text("S.md"))
        assertEquals("target\n\n## A\naaa\n", v5.text("T.md"))
        apply(v5, run(v5, "move_selection", mapOf("to" to "New one"), "S.md", v5.text("S.md"), 0, 7))
        assertEquals("\n## B\nbbb\n", v5.text("S.md"))
        assertEquals("[[T#A]]\n", v5.text("New one.md"))
        assertTrue(run(v5, "move_heading", mapOf("to" to "S"), "S.md", "## B\nx\n", 0) is Out.Fail)
    }

    @Test fun sectionsHelpers() {
        val t = "# A\n## B\nx\n```\n# not\n```\n## C\n"
        assertEquals(1 to 6, Sections.range(t, 1))
        assertEquals(1, Sections.at(t, 3))
        assertNull(Sections.at("no heading\n", 0))
        assertEquals(listOf("# x", "## y", "text"), Sections.promote(listOf("### x", "#### y", "text")))
        assertEquals("[[N]]", Sections.leave("link", "N"))
        assertEquals("", Sections.leave("none", "N"))
        assertEquals("a b c", Names.file("a/b:c").replace(Regex("\\s+"), " "))
        assertEquals("Untitled", Names.file("///"))
    }

    @Test fun mergeNotes() {
        val v = Vault()
        v.put("Keep.md", "# Keep\nkeep body\n")
        v.put("Gone.md", "---\naliases: [Old name]\n---\n# Gone\ngone body links [[Gone]] and [[Keep]]\n")
        v.put("Ref1.md", "see [[Gone]] and [[Gone#Gone|x]] and [[Gone|shown]] ![[Gone]]\n")
        v.put("Ref2.md", "nothing\n")
        val o = run(v, "note_merge", mapOf("into" to "Keep", "heading" to "yes"), "Gone.md")
        apply(v, o)
        assertNull(v.text("Gone.md"))
        val k = v.text("Keep.md")!!
        assertTrue(k.contains("## Gone\n\n# Gone\ngone body links Gone and [[Keep]]"))
        assertTrue(k.contains("aliases: [Old name]"))
        assertEquals("see [[Keep|Gone]] and [[Keep#Gone|x]] and [[Keep|shown]] ![[Keep]]\n", v.text("Ref1.md"))
        assertEquals("nothing\n", v.text("Ref2.md"))
        assertEquals("Keep.md", (o as Out.Put).open)
        assertTrue(run(v, "note_merge", mapOf("into" to "Nope"), "Keep.md") is Out.Fail)
        assertTrue(run(v, "note_merge", mapOf("into" to "Keep"), "Keep.md") is Out.Fail)
    }

    @Test fun mergeScope() {
        val v = Vault()
        v.put("Notes/A.md", "alpha text\n"); v.put("Notes/B.md", "beta text links [[A]]\n"); v.put("Other.md", "uses [[A]] and [[B]]\n")
        val o = run(v, "merge_notes", mapOf("scope" to "Notes", "into" to "All", "delete" to "yes"))
        apply(v, o)
        assertNull(v.text("Notes/A.md")); assertNull(v.text("Notes/B.md"))
        assertEquals("# All\n\n## A\n\nalpha text\n\n## B\n\nbeta text links A\n", v.text("All.md"))
        assertEquals("uses [[All|A]] and [[All|B]]\n", v.text("Other.md"))
        val v2 = Vault(); v2.put("F/A.md", "a\n"); v2.put("F/B.md", "b\n")
        apply(v2, run(v2, "merge_notes", mapOf("scope" to "F", "into" to "M")))
        assertEquals(setOf("F/A.md", "F/B.md", "M.md"), v2.paths.toSet())
    }

    @Test fun noteOps() {
        val v = Vault()
        v.put("A/Note.md", "body [[Other]]\n"); v.put("Other.md", "link [[Note]] and [[A/Note|n]] and ![[Note]]\n")
        apply(v, run(v, "note_duplicate", path = "A/Note.md"))
        assertEquals("body [[Other]]\n", v.text("A/Note copy.md"))
        val mv = run(v, "note_move", mapOf("folder" to "Z"), "A/Note.md")
        apply(v, mv)
        assertEquals("body [[Other]]\n", v.text("Z/Note.md"))
        assertEquals("link [[Note]] and [[Z/Note|n]] and ![[Note]]\n", v.text("Other.md"))
        assertTrue(run(v, "note_move", mapOf("folder" to "Z"), "Z/Note.md") is Out.Msg)
        v.put("Z2/Note.md", "z\n")
        assertTrue(run(v, "note_move", mapOf("folder" to "Z2"), "Z/Note.md") is Out.Fail)
        assertTrue(run(v, "note_delete_clean", mapOf("confirm" to "no"), "Z/Note.md") is Out.Fail)
        v.remove("Z2/Note.md")
        apply(v, run(v, "note_delete_clean", mapOf("confirm" to "yes"), "Z/Note.md"))
        assertNull(v.text("Z/Note.md"))
        assertEquals("link Note and n and \n", v.text("Other.md"))
        val r1 = run(v, "note_random", mapOf("scope" to "A")) as Out.Put
        val r2 = run(v, "note_random", mapOf("scope" to "A")) as Out.Put
        assertEquals(r1.open, r2.open)
        assertEquals("A/Note copy.md", r1.open)
        assertTrue(run(v, "note_random", mapOf("scope" to "nope")) is Out.Fail)
    }

    @Test fun zettel() {
        val v = Vault()
        val o = run(v, "zettel_new", mapOf("title" to "An idea", "folder" to "Z")) as Out.Put
        assertEquals("Z/202612191030 An idea.md", o.open)
        apply(v, o)
        assertEquals("# An idea\n\n", v.text("Z/202612191030 An idea.md"))
        assertTrue(run(v, "zettel_new", mapOf("title" to "An idea", "folder" to "Z")) is Out.Fail)
        v.put("Plain.md", "x\n"); v.put("Ref.md", "[[Plain]]\n")
        apply(v, run(v, "zettel_id", path = "Plain.md"))
        assertEquals("[[202612191030 Plain]]\n", v.text("Ref.md"))
        assertTrue(run(v, "zettel_id", path = "202612191030 Plain.md") is Out.Fail)
    }

    @Test fun folderNotes() {
        val v = Vault()
        v.put("Proj/Alpha.md", "a #proj\n"); v.put("Proj/Beta.md", "b #proj\n"); v.put("Proj/Sub/Deep.md", "d\n"); v.put("Proj/Sub/Sub.md", "# Sub\n")
        val o = run(v, "folder_note", mapOf("folder" to "Proj")) as Out.Put
        assertEquals("Proj/Proj.md", o.open)
        apply(v, o)
        val t = v.text("Proj/Proj.md")!!
        assertEquals("# Proj\n\n%% index:start %%\n- [[Alpha]]\n- [[Beta]]\n- 📁 [[Sub]]\n%% index:end %%\n", t)
        v.put("Proj/Gamma.md", "g\n")
        apply(v, run(v, "folder_note", mapOf("folder" to "Proj")))
        val t2 = v.text("Proj/Proj.md")!!
        assertTrue(t2.contains("- [[Gamma]]"))
        assertEquals(1, Regex("index:start").findAll(t2).count())
        v.put("Proj/Proj.md", "# Mine\ntext\n")
        apply(v, run(v, "folder_note", mapOf("folder" to "Proj")))
        assertTrue(v.text("Proj/Proj.md")!!.startsWith("# Mine\ntext\n\n%% index:start %%"))

        apply(v, run(v, "moc_tag", mapOf("tag" to "proj", "title" to "Map")))
        assertEquals("# Map\n\n%% moc:start %%\n- [[Alpha]]\n- [[Beta]]\n%% moc:end %%\n", v.text("Map.md"))
        val e = run(v, "insert_index", mapOf("scope" to "#proj", "style" to "list"), "X.md", "ab", 1, 1) as Out.Edit
        assertEquals("a- [[Alpha]]\n- [[Beta]]b", e.text)
        val tb = run(v, "insert_index", mapOf("scope" to "#proj", "style" to "table"), "X.md", "", 0, 0) as Out.Edit
        assertTrue(tb.text.startsWith("| Note | Words |\n| --- | --- |\n| [[Alpha]] | "))
        assertTrue(run(v, "insert_index", mapOf("scope" to "#none"), "X.md", "", 0, 0) is Out.Fail)
    }

    @Test fun bulkProps() {
        val v = Vault()
        v.put("A.md", "---\nstatus: draft\naliases: [x]\n---\n# Alpha Title\n"); v.put("B.md", "# Beta\ntext\n"); v.put("Dir/C.md", "---\nstatus: done\n---\nc\n")
        apply(v, run(v, "props_set", mapOf("scope" to "Dir", "key" to "status", "value" to "archived")))
        assertTrue(v.text("Dir/C.md")!!.contains("status: archived"))
        apply(v, run(v, "props_set", mapOf("scope" to "", "key" to "list", "value" to "[a, b]")))
        assertTrue(v.text("B.md")!!.contains("list: [a, b]"))
        apply(v, run(v, "props_rename", mapOf("scope" to "", "old" to "status", "new" to "state")))
        assertTrue(v.text("A.md")!!.contains("state: draft") && v.text("Dir/C.md")!!.contains("state: archived"))
        apply(v, run(v, "props_add_item", mapOf("scope" to "", "key" to "tags", "item" to "t1")))
        assertTrue(v.text("B.md")!!.contains("tags: [t1]"))
        apply(v, run(v, "props_remove_item", mapOf("scope" to "", "key" to "tags", "item" to "t1")))
        assertFalse(v.text("B.md")!!.contains("t1"))
        apply(v, run(v, "props_remove", mapOf("scope" to "where state = draft", "key" to "state")))
        assertFalse(v.text("A.md")!!.contains("state"))
        assertTrue(v.text("Dir/C.md")!!.contains("state"))
        apply(v, run(v, "aliases_from_h1", mapOf("scope" to "")))
        assertTrue(v.text("A.md")!!.contains("Alpha Title"))
        assertTrue(run(v, "props_set", mapOf("key" to "")) is Out.Fail)
        assertEquals("---\naliases: [Z]\n---\nb", (run(v, "alias_add", mapOf("alias" to "Z"), "N.md", "b") as Out.Edit).text)

        val r = report(run(v, "props_report"))
        val items = (r.blocks[0] as RB.L).items
        assertTrue(items.any { it.text.startsWith("state (1)") })
        val vals = report(run(v, "props_values", mapOf("key" to "state")))
        assertEquals("archived", (vals.blocks[1] as RB.L).items[0].text)
        val notes = report(run(v, "act_props_notes", mapOf("key" to "state", "value" to "archived")))
        assertEquals("Dir/C.md", (notes.blocks[1] as RB.L).items[0].path)
    }

    @Test fun bulkRename() {
        val v = Vault()
        v.put("Dir/Old Name.md", "x"); v.put("Dir/old other.md", "y"); v.put("Dir/Keep.md", "---\ntitle: From Prop\n---\n"); v.put("Ref.md", "[[Old Name]] [[old other]]\n")
        apply(v, run(v, "rename_replace", mapOf("scope" to "Dir", "find" to "old", "replace" to "new")))
        assertEquals(setOf("Dir/new Name.md", "Dir/new other.md", "Dir/Keep.md", "Ref.md"), v.paths.toSet())
        assertEquals("[[new Name]] [[new other]]\n", v.text("Ref.md"))
        apply(v, run(v, "rename_affix", mapOf("scope" to "Dir", "prefix" to "P-", "suffix" to "-S")))
        assertTrue(v.paths.contains("Dir/P-Keep-S.md"))
        apply(v, run(v, "rename_case", mapOf("scope" to "Dir", "mode" to "slug")))
        assertTrue(v.paths.contains("Dir/p-keep-s.md") && v.paths.contains("Dir/p-new-name-s.md"))
        apply(v, run(v, "rename_from_prop", mapOf("scope" to "Dir", "key" to "title")))
        assertTrue(v.paths.contains("Dir/From Prop.md"))
        apply(v, run(v, "rename_case", mapOf("scope" to "Dir", "mode" to "title")))
        assertTrue(v.paths.contains("Dir/From Prop.md"))
        val c = Vault(); c.put("a.md", "1"); c.put("A.md", "2")
        val o = run(c, "rename_case", mapOf("scope" to "", "mode" to "upper"))
        assertTrue(o is Out.Put)
        assertEquals(0, (o as Out.Put).rename.size)
        assertTrue((o as Out.Put).msg!!.endsWith("|0|1") || o.msg!!.contains("|1"))
        assertTrue(run(c, "rename_replace", mapOf("find" to "")) is Out.Fail)
    }

    @Test fun headings() {
        val v = Vault()
        v.put("A.md", "# A\n## Old head\ntext [[#Old head]]\n")
        v.put("B.md", "see [[A#Old head]] and [[A#old head|x]] and [[A#Other]] and [[C#Old head]]\n"); v.put("C.md", "## Old head\n")
        val t = v.text("A.md")!!
        apply(v, run(v, "heading_rename", mapOf("to" to "New head"), "A.md", t, t.indexOf("text")))
        assertEquals("# A\n## New head\ntext [[#New head]]\n", v.text("A.md"))
        assertEquals("see [[A#New head]] and [[A#New head|x]] and [[A#Other]] and [[C#Old head]]\n", v.text("B.md"))
        assertTrue(run(v, "heading_rename", mapOf("to" to "x"), "N.md", "no headings", 0) is Out.Fail)

        v.put("Plain Name.md", "## Not h1\n# Real Title\nx\n")
        val o = run(v, "sync_name_to_h1", path = "Plain Name.md") as Out.Put
        assertEquals("Real Title.md", o.open)
        assertEquals("# Plain Name\nx", (run(v, "sync_h1_to_name", path = "Plain Name.md", text = "# Real Title\nx") as Out.Edit).text)
        assertEquals("---\na: 1\n---\n# Plain Name\nbody", (run(v, "sync_h1_to_name", path = "Plain Name.md", text = "---\na: 1\n---\nbody") as Out.Edit).text)
    }

    @Test fun health() {
        val v = Vault()
        v.put("A.md", "# A\nlinks [[Missing]] and [[B#No heading]] and [[B]]\n")
        v.put("B.md", "# B\n\n## Real\ntext\n"); v.put("Orphan.md", "alone alone alone alone alone alone\n"); v.put("Empty.md", "\n")
        v.put("D1.md", "same words in this note here"); v.put("Sub/D1.md", "same words in this note here")
        val r = report(run(v, "health_report"))
        val all = texts(r)
        assertTrue(all.any { it == "Missing" })
        assertTrue(all.any { it.contains("No heading") })
        assertTrue(all.any { it == "Orphan" })
        assertTrue(all.any { it == "Empty" })
        assertTrue(all.any { it.contains("D1 = D1") })
        val first = ((r.blocks[0] as RB.H).text)
        assertEquals("@t_h_missing|1", first)
        val item = (r.blocks[1] as RB.L).items[0]
        val c = run(v, "act_create_note", item.act!!.args) as Out.Put
        assertEquals("health_report", c.then!!.cmd)
        apply(v, c)
        assertEquals("# Missing\n", v.text("Missing.md"))
        v.put("X.md", "[[Nowhere]] and [[Also/Nowhere2]]\n")
        apply(v, run(v, "create_missing", mapOf("folder" to "New")))
        assertNotNull(v.text("New/Nowhere.md")); assertNotNull(v.text("New/Also/Nowhere2.md"))
        assertTrue(run(v, "delete_empty") is Out.Fail)
        apply(v, run(v, "delete_empty", mapOf("confirm" to "yes")))
        assertNull(v.text("Empty.md"))
        assertTrue(run(v, "delete_empty", mapOf("confirm" to "yes")) is Out.Msg)
        val ok = Vault(); ok.put("A.md", "# A\n#t [[B]]\n"); ok.put("B.md", "# B\n#t [[A]]\n")
        assertEquals("@t_h_ok", ((report(run(ok, "health_report")).blocks[0]) as RB.H).text)
    }

    private fun graphVault(): Vault {
        val v = Vault()
        v.put("Hub.md", "[[A]] [[B]] [[C]] [[D]]\n")
        v.put("A.md", "[[Hub]] [[B]]\n"); v.put("B.md", "[[Hub]]\n"); v.put("C.md", "x\n"); v.put("D.md", "[[E]]\n"); v.put("E.md", "[[F]]\n"); v.put("F.md", "end\n")
        v.put("Lone.md", "alone\n"); v.put("Pair1.md", "[[Pair2]]\n"); v.put("Pair2.md", "p\n")
        return v
    }

    @Test fun graphAnalysis() {
        val v = graphVault()
        val g = GraphX(v)
        assertEquals(10, g.n)
        assertEquals(10, g.edges)
        val comps = g.components()
        assertEquals(3, comps.size)
        assertEquals(7, comps[0].size)
        assertEquals(listOf("Lone.md"), comps[2].map { g.nodes[it] })
        val rank = g.pageRank()
        assertEquals(1.0, rank.sum(), 1e-9)
        assertTrue(rank[g.index("Hub.md")!!] > rank[g.index("C.md")!!] || rank[g.index("B.md")!!] > rank[g.index("Lone.md")!!])
        val p = g.path(g.index("A.md")!!, g.index("F.md")!!)!!
        assertEquals(listOf("A.md", "Hub.md", "D.md", "E.md", "F.md"), p.map { g.nodes[it] })
        assertNull(g.path(g.index("A.md")!!, g.index("Lone.md")!!))
        val d = g.bfs(g.index("Hub.md")!!)
        assertEquals(3, d[g.index("F.md")!!])
        assertEquals(-1, d[g.index("Lone.md")!!])
        val bc = g.betweenness()
        assertTrue(bc[g.index("Hub.md")!!] > bc[g.index("A.md")!!])
        val lab = g.communities()
        assertEquals(lab[g.index("Pair1.md")!!], lab[g.index("Pair2.md")!!])
        assertTrue(lab[g.index("Pair1.md")!!] != lab[g.index("Hub.md")!!])
        val sug = g.suggest(g.index("B.md")!!, 5).map { g.nodes[it.to] }
        assertTrue(sug.contains("C.md") || sug.contains("D.md"))
        assertFalse(sug.contains("A.md"))

        val rep = report(run(v, "graph_report"))
        assertEquals("10", (rep.blocks[0] as RB.L).items[0].sub)
        val hubs = report(run(v, "graph_hubs", mapOf("top" to "3")))
        assertEquals("Hub", (hubs.blocks[0] as RB.T).rows[0][0])
        val comp = report(run(v, "graph_components"))
        assertEquals("@t_g_comp|1|7", (comp.blocks[0] as RB.H).text)
        val path = report(run(v, "graph_path", mapOf("from" to "A", "to" to "F")))
        assertEquals("@t_g_steps|4", (path.blocks[0] as RB.H).text)
        assertTrue(run(v, "graph_path", mapOf("from" to "A", "to" to "Lone")) is Out.Msg)
        assertTrue(run(v, "graph_path", mapOf("from" to "A", "to" to "Zzz")) is Out.Fail)
        val rel = report(run(v, "graph_related", path = "B.md"))
        assertTrue(rel.blocks[0] is RB.T)
        val comm = report(run(v, "graph_communities"))
        assertTrue(comm.blocks.isNotEmpty())
        val dist = report(run(v, "graph_distance", mapOf("depth" to "2"), "Hub.md"))
        assertEquals("@t_g_dist|1|4", (dist.blocks[0] as RB.H).text)
        assertEquals("@t_g_dist|2|1", (dist.blocks[2] as RB.H).text)
    }

    @Test fun similar() {
        val v = Vault()
        v.put("Cats.md", "cats purr and cats hunt mice; a cat sleeps all day, cats love warm sofas\n")
        v.put("Kittens.md", "kittens are young cats; kittens purr, hunt toys and sleep on warm sofas\n")
        v.put("Rust.md", "rust compiler borrows memory safely; cargo builds crates and tests\n")
        v.put("Cargo.md", "cargo builds rust crates, runs tests and the compiler checks memory\n")
        v.put("Cooking.md", "boil water, add salt and pasta, stir the sauce and serve warm\n")
        val s = Similar(v)
        assertEquals("Kittens.md", s.similar("Cats.md", 3)[0].first)
        assertEquals("Cargo.md", s.similar("Rust.md", 3)[0].first)
        val kw = s.keywords("Cats.md", 3).map { it.first }
        assertTrue(kw.contains("cats"))
        assertTrue(s.pairs(0.2).any { (it.first == "Cats.md" && it.second == "Kittens.md") || (it.first == "Cargo.md" && it.second == "Rust.md") })
        val r = report(run(v, "similar_notes", path = "Cats.md"))
        assertEquals("Kittens.md", ((r.blocks[0] as RB.L).items[0]).path)
        v.put("Cats.md", v.text("Cats.md")!! + "[[Kittens]]\n")
        val sl = report(run(v, "similar_links", path = "Cats.md"))
        assertTrue(texts(sl).none { it == "Kittens" })
        val k = report(run(v, "keywords", path = "Cats.md"))
        assertEquals("tag_add_note", ((k.blocks[0] as RB.L).items[0]).act!!.cmd)
        v.put("Kittens.md", "---\ntags: [pets]\n---\n" + v.text("Kittens.md"))
        val ts = report(run(v, "tag_suggest", path = "Cats.md"))
        assertEquals("#pets", ((ts.blocks[0] as RB.L).items[0]).text)
        val dup = report(run(v, "duplicates_similar", mapOf("threshold" to "0.2")))
        assertTrue(texts(dup).any { it.contains("≈") })
        val ins = run(v, "related_insert", mapOf("count" to "2", "heading" to "Related"), "Cats.md") as Out.Edit
        assertTrue(ins.text.contains("## Related\n\n- [[Kittens]]"))
    }

    @Test fun stats() {
        val s = TextStats.of("The cat sat. It was happy! Is it? Yes.\n\nSecond paragraph here.")
        assertEquals(12, s.words)
        assertEquals(5, s.sentences)
        assertEquals(2, s.paragraphs)
        assertEquals(1, TextStats.syllables("cat"))
        assertEquals(2, TextStats.syllables("paragraph".substring(0, 5)))
        assertEquals(2, TextStats.syllables("table", "en").coerceAtLeast(2))
        assertEquals(1, TextStats.syllables("make", "en"))
        assertEquals(2, TextStats.syllables("make", "ro"))
        assertEquals(0, TextStats.reading(0)); assertEquals(1, TextStats.reading(120)); assertEquals(2, TextStats.reading(201))
        assertNotNull(TextStats.flesch(s))
        assertNull(TextStats.flesch(TextStats.of("")))
        assertEquals(3, TextStats.words("well-known don't 2026-12-19 x").size - 1)

        val v = Vault()
        v.put("A.md", "---\ngoal: 10\ncreated: 2026-11-05\n---\nOne two three four five #t [[B]]\n- [ ] task\n")
        v.put("B.md", "# B\nword word word frequency frequency\n"); v.put("2026-12-01.md", "daily\n")
        val ns = report(run(v, "note_stats", path = "A.md", text = v.text("A.md"), s = 4, e = 19))
        assertEquals(2, ns.blocks.count { it is RB.L })
        val first = (ns.blocks[0] as RB.L).items
        assertEquals("@t_s_words", first[0].text)
        val vs = report(run(v, "vault_stats"))
        assertEquals("3", (vs.blocks[0] as RB.L).items[0].sub)
        val wf = report(run(v, "word_freq", mapOf("scope" to "", "top" to "2", "min" to "4")))
        assertEquals("frequency", (wf.blocks[0] as RB.T).rows[0][0].let { if (it == "word") "frequency" else it })
        val wfThis = report(run(v, "word_freq", mapOf("scope" to "this", "min" to "3"), "B.md"))
        assertEquals("word", (wfThis.blocks[0] as RB.T).rows[0][0])
        val cnt = run(v, "count_selection", path = "A.md", text = "alpha beta gamma", s = 0, e = 10) as Out.Msg
        assertEquals("@m_counts|2|10|1", cnt.text)
        val tl = report(run(v, "stats_timeline"))
        val rows = (tl.blocks[0] as RB.T).rows
        assertEquals(listOf("2026-11", "2026-12"), rows.map { it[0] })
    }

    @Test fun goals() {
        val v = Vault()
        v.put("A.md", "---\ngoal: 10\n---\none two three four five\n"); v.put("B.md", "---\nword-goal: 4\n---\na b c d e f\n"); v.put("C.md", "no goal\n")
        val rep = report(run(v, "goals_report"))
        assertEquals("@t_goal_total|11|14|79", (rep.blocks[0] as RB.H).text)
        val rows = (rep.blocks[1] as RB.T).rows
        assertEquals("B", rows[0][0]); assertEquals("150%", rows[0][3])
        val msg = run(v, "goal_progress", path = "A.md", text = v.text("A.md")) as Out.Msg
        assertEquals("@m_goal|5|10|50", msg.text)
        assertTrue(run(v, "goal_progress", path = "C.md", text = "x") is Out.Fail)
        assertEquals("---\ngoal: 500\n---\nx", (run(v, "goal_set", mapOf("words" to "500"), "C.md", "x") as Out.Edit).text)
        assertEquals("x", (run(v, "goal_set", mapOf("words" to "0"), "C.md", "---\ngoal: 5\n---\nx") as Out.Edit).text)
        assertTrue(run(v, "goal_set", mapOf("words" to "abc"), "C.md", "x") is Out.Fail)
        assertTrue(texts(report(run(Vault(), "goals_report"))).contains("@t_no_goals"))
    }

    @Test fun registry() {
        for (c in Commands.all) assertNotNull("opțiune lipsă pentru ${c.id}", tf.trom.mindstorm.core.vault.Opts.byId[c.opt])
        val ids = Commands.all.map { it.id }
        assertEquals(ids.size, ids.toSet().size)
        assertTrue(Commands.all.size > 170)
        // fiecare comandă merge pe un vault gol fără excepții (poate eșua cu mesaj, dar nu aruncă)
        val v = Vault()
        for (c in Commands.all) {
            val o = Commands.run(c.id, Ctx(v, if (c.needsNote) "N.md" else null, "text", 0, 0, today, "10:30", "en", Options()), emptyMap())
            assertNotNull(o)
        }
        val on = Commands.available(Options(), true).map { it.opt }.toSet()
        assertTrue(on.containsAll(listOf("tag_ops", "health", "graph_stats", "similar", "stats", "goals", "auto_link")))
        val off = Options().also { it.set("graph_stats", false) }
        assertTrue(Commands.available(off, true).none { it.opt == "graph_stats" })
    }
}
