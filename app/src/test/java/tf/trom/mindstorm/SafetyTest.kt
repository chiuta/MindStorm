package tf.trom.mindstorm

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import tf.trom.mindstorm.core.vault.*
import java.io.File

/** Slice 6, partea 1: fișiere ascunse, istoric de versiuni, diferențe, criptare, blocuri și referințe. */
class SafetyTest {
    private val today = "2026-12-19"

    private fun ctx(v: Vault, path: String? = null, text: String? = null, s: Int = 0, e: Int = s, time: String = "10:00") =
        Ctx(v, path, text ?: (path?.let { v.text(it) } ?: ""), s, e, today, time, "en", Options())

    private fun run(v: Vault, id: String, args: Map<String, String> = emptyMap(), path: String? = null, text: String? = null, s: Int = 0, e: Int = s, time: String = "10:00"): Out =
        Commands.find(id)!!.run(ctx(v, path, text, s, e, time), args)

    private fun put(o: Out): Out.Put { assertTrue("got $o", o is Out.Put); return o as Out.Put }

    // ---------------------------------------------------------------- fișiere ascunse

    @Test fun hiddenFiles() {
        val v = Vault()
        v.put("A.md", "a")
        v.put(".history/A/2026-12-19T10-00.md", "old")
        assertEquals(listOf("A.md"), v.paths)
        assertEquals(1, v.size)
        assertEquals("old", v.text(".history/A/2026-12-19T10-00.md"))
        assertEquals(listOf(".history/A/2026-12-19T10-00.md"), v.hidden())
        assertTrue(v.hidden("x").isEmpty())
        assertNull(v.info(".history/A/2026-12-19T10-00.md"))
        v.remove(".history/A/2026-12-19T10-00.md")
        assertTrue(v.hidden().isEmpty())
        // salvarea nu atinge fișierele ascunse (linter, proprietăți automate)
        val o = Options(mapOf("lint_save" to true, "modified" to true, "created" to true))
        assertEquals("x  y", Hooks.beforeSave(".history/A/z.md", "x  y", null, o, today))
    }

    @Test fun storeKeepsHistory() {
        val d = File.createTempFile("vault", "dir").also { it.delete(); it.mkdirs() }
        try {
            VaultStore.save(d, "A.md", "one")
            VaultStore.save(d, ".history/A/2026-12-19T10-00.md", "zero")
            VaultStore.save(d, ".obsidian/x.md", "ignored")
            val v = VaultStore.load(d)
            assertEquals(listOf("A.md"), v.paths)
            assertEquals("zero", v.text(".history/A/2026-12-19T10-00.md"))
            assertNull(v.text(".obsidian/x.md"))
            VaultStore.delete(d, ".history/A/2026-12-19T10-00.md")
            assertTrue(VaultStore.load(d).hidden().isEmpty())
        } finally { d.deleteRecursively() }
    }

    // ---------------------------------------------------------------- diferențe

    @Test fun lineDiff() {
        val d = LineDiff.lines("a\nb\nc\nd", "a\nB\nc\nd\ne")
        assertEquals(listOf(' ' to "a", '-' to "b", '+' to "B", ' ' to "c", ' ' to "d", '+' to "e"), d)
        assertEquals(2 to 1, LineDiff.stat(d))
        assertEquals(listOf('+' to "x"), LineDiff.lines("", "x").filter { it.first != ' ' })
        assertEquals(emptyList<Pair<Char, String>>(), LineDiff.lines("same", "same").filter { it.first != ' ' })
        val long = (1..30).joinToString("\n") { "l$it" }
        val c = LineDiff.context(LineDiff.lines(long, long.replace("l15", "X")), 1)
        assertEquals(listOf('~' to "…", ' ' to "l14", '-' to "l15", '+' to "X", ' ' to "l16", '~' to "…"), c)
        // mutări: diferența se poate aplica înapoi
        val a = "1\n2\n3\n4\n5"
        val b = "5\n1\n2\n3\n4"
        val dd = LineDiff.lines(a, b)
        assertEquals(a, dd.filter { it.first != '+' }.joinToString("\n") { it.second })
        assertEquals(b, dd.filter { it.first != '-' }.joinToString("\n") { it.second })
    }

    // ---------------------------------------------------------------- istoric

    private fun apply(v: Vault, p: Plan) { p.apply(v) }

    @Test fun historySnapshots() {
        val v = Vault()
        v.put("A.md", "two")
        apply(v, History.onSave(v, "A.md", "one", "two", today, "10:00"))
        assertEquals(listOf(".history/A/2026-12-19T10-00.md"), v.hidden())
        assertEquals("one", v.text(".history/A/2026-12-19T10-00.md"))
        // în aceeași rafală (≤5 minute) nu se mai face alt instantaneu
        assertTrue(History.onSave(v, "A.md", "two", "three", today, "10:03").isEmpty)
        // după pauză, starea veche se păstrează
        apply(v, History.onSave(v, "A.md", "three", "four", today, "10:09"))
        val vs = History.versions(v, "A.md")
        assertEquals(listOf("2026-12-19T10-09", "2026-12-19T10-00"), vs.map { it.stamp })
        assertEquals("10:09", vs[0].time)
        assertEquals("three", v.text(vs[0].file))
        // același text ca ultimul instantaneu: nimic
        assertTrue(History.onSave(v, "A.md", "three", "five", today, "10:30").isEmpty)
        // note noi, goale sau fără schimbare
        assertTrue(History.onSave(v, "B.md", null, "x", today, "10:30").isEmpty)
        assertTrue(History.onSave(v, "B.md", "x", "x", today, "10:30").isEmpty)
        assertTrue(History.onSave(v, "B.md", " ", "x", today, "10:30").isEmpty)
        assertTrue(History.onSave(v, ".history/A/z.md", "x", "y", today, "10:30").isEmpty)
        // etichetă
        val f = History.file("A.md", "2026-12-19T10-10", "Draft v1!")
        assertEquals(".history/A/2026-12-19T10-10~draft-v1.md", f)
        v.put(f, "labelled")
        val vs2 = History.versions(v, "A.md")
        assertEquals("draft-v1", vs2[0].label)
        assertEquals(History.notePath(f), "A.md")
        assertNull(History.notePath("x/y.md"))
        // note în subdosare nu se amestecă
        v.put(".history/A/B/2026-12-19T09-00.md", "sub")
        assertEquals(3, History.versions(v, "A.md").size)
        assertEquals(1, History.versions(v, "A/B.md").size)
    }

    @Test fun historyPrune() {
        fun ver(d: String, t: String, label: String? = null) = Version(".history/A/${d}T$t.md", "${d}T$t", label)
        val vs = listOf(
            ver("2026-12-18", "10-00"), ver("2026-12-18", "11-00"), ver("2026-12-19", "09-00"),
            ver("2026-11-19", "10-00"), ver("2026-11-19", "12-00"), ver("2026-11-19", "13-00", "keep"),
        )
        val del = History.prune(vs, keep = 60)
        // luna trecută: doar cea mai nouă dintre cele fără etichetă; eticheta rămâne
        assertEquals(setOf(".history/A/2026-11-19T10-00.md"), del.toSet())
        assertEquals(3, History.prune((1..5).map { ver("2026-12-19", "0$it-00") }, keep = 2).size)
        assertTrue(History.prune(emptyList()).isEmpty())
    }

    @Test fun historyDeleteRenameAndRecovery() {
        val v = Vault()
        v.put("B.md", "keep me")
        val p = History.onDelete(v, "B.md", today, "11:00")
        assertEquals(listOf(".history/B/2026-12-19T11-00~deleted.md" to "keep me"), p.write)
        apply(v, p)
        v.remove("B.md")
        val d = History.deleted(v)
        assertEquals(listOf("B.md"), d.map { it.first })
        // reapelul nu dublează
        v.put("B.md", "keep me")
        assertTrue(History.onDelete(v, "B.md", today, "11:01").isEmpty)
        v.remove("B.md")
        // recuperare prin comandă
        val r = put(run(v, "act_hist_undelete", mapOf("path" to "B.md")))
        assertEquals(listOf("B.md" to "keep me"), r.write)
        assertEquals("B.md", r.open)
        v.put("B.md", "keep me")
        assertTrue(History.deleted(v).isEmpty())
        assertTrue(run(v, "act_hist_undelete", mapOf("path" to "B.md")) is Out.Fail)

        // mutarea notei mută și istoricul
        v.put("A.md", "now")
        apply(v, History.onSave(v, "A.md", "was", "now", today, "10:00"))
        val mv = History.onRename(v, "A.md", "Sub/A2.md")
        apply(v, mv)
        assertTrue(History.versions(v, "A.md").isEmpty())
        assertEquals(listOf("was"), History.versions(v, "Sub/A2.md").map { v.text(it.file) })
        assertTrue(History.onRename(v, "Nope.md", "X.md").isEmpty)
    }

    @Test fun historyCommands() {
        val v = Vault()
        v.put("A.md", "line1\nline2")
        apply(v, History.onSave(v, "A.md", "line1\nold", "line1\nline2", today, "09:00"))
        // listă
        val rep = run(v, "hist_list", path = "A.md") as Out.Show
        val items = (rep.report.blocks[1] as RB.L).items
        assertEquals(1, items.size)
        assertEquals("act_hist_diff", items[0].act!!.cmd)
        assertEquals("@t_hist_delta|1|1", items[0].sub)
        assertTrue(History.report(v, "Z.md", "").blocks[0] is RB.H)
        // diferență
        val diff = run(v, "act_hist_diff", items[0].act!!.args, path = "A.md") as Out.Show
        assertTrue(diff.report.blocks[0] is RB.Diff)
        assertTrue((diff.report.blocks[0] as RB.Diff).lines.containsAll(listOf('-' to "old", '+' to "line2")))
        val restoreAct = ((diff.report.blocks[1] as RB.L).items[0]).act!!
        assertEquals("act_hist_restore", restoreAct.cmd)
        // restaurare: textul curent se păstrează întâi
        val r = put(run(v, "act_hist_restore", restoreAct.args, path = "A.md", time = "10:30"))
        assertEquals(2, r.write.size)
        assertEquals(".history/A/2026-12-19T10-30~before-restore.md" to "line1\nline2", r.write[0])
        assertEquals("A.md" to "line1\nold", r.write[1])
        // restaurare prin comandă cu parametru
        val c = Commands.find("hist_restore")!!
        val ps = c.params(ctx(v, "A.md"))
        assertEquals(1, ps[0].choices.size)
        assertEquals("2026-12-19T09-00", ps[0].def)
        assertEquals("A.md" to "line1\nold", put(run(v, "hist_restore", mapOf("version" to "2026-12-19T09-00"), path = "A.md")).write.last())
        assertTrue(run(v, "hist_restore", mapOf("version" to "nope"), path = "A.md") is Out.Fail)
        // instantaneu manual
        val s = put(run(v, "hist_snapshot", mapOf("label" to "Before big edit"), path = "A.md", time = "10:15"))
        assertEquals(".history/A/2026-12-19T10-15~before-big-edit.md" to "line1\nline2", s.write[0])
        assertEquals(".history/A/2026-12-19T10-15~manual.md", put(run(v, "hist_snapshot", path = "A.md", time = "10:15")).write[0].first)
        // ștergerea istoricului cere confirmare
        assertTrue(run(v, "hist_clear", path = "A.md") is Out.Fail)
        val cl = put(run(v, "hist_clear", mapOf("confirm" to "yes"), path = "A.md"))
        assertEquals(1, cl.delete.size)
        // note șterse
        assertTrue((run(v, "hist_deleted") as Out.Show).report.blocks[0] is RB.H)
    }

    // ---------------------------------------------------------------- criptare

    private val gold = "%%enc:v1:AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGyHBfng76WTjSiWeBupNzEKhoC0CGL+x6fwLaQG91waHSQ==%%"

    @Test fun crypt() {
        val salt = ByteArray(16) { it.toByte() }
        val nonce = ByteArray(12) { (16 + it).toByte() }
        // valoare de referință: aceeași pe Android, iOS și în orice implementare AES-256-GCM + PBKDF2-HMAC-SHA256 (100 000)
        assertEquals(gold, Crypt.encrypt("Secret ✓ ăâî", "correct horse", salt, nonce))
        assertEquals("Secret ✓ ăâî", Crypt.decrypt(gold, "correct horse"))
        assertNull(Crypt.decrypt(gold, "wrong"))
        assertNull(Crypt.decrypt("%%enc:v1:AAAA%%", "x"))
        assertNull(Crypt.decrypt("not base64 at all !!", "x"))
        val a = Crypt.encrypt("same", "pw")
        val b = Crypt.encrypt("same", "pw")
        assertTrue(a != b)
        assertEquals("same", Crypt.decrypt(a, "pw"))
        assertEquals(2, Crypt.count("x $a y $b z"))
        assertFalse(Crypt.has("plain %% text %%"))
        // o zonă a textului
        val text = "Public line\nSecret part here\nTail"
        val (enc, pos) = Crypt.encryptRange(text, text.indexOf("Secret"), text.indexOf("\nTail"), "pw")
        assertTrue(enc.startsWith("Public line\n%%enc:v1:") && enc.endsWith("%%\nTail"))
        assertEquals(enc.length - 5, pos)
        assertFalse(enc.contains("Secret"))
        val (dec, ok, bad) = Crypt.decryptAll(enc, 0, 0, "pw")
        assertEquals(text, dec)
        assertEquals(1 to 0, ok to bad)
        val (same, ok2, bad2) = Crypt.decryptAll(enc, 0, 0, "other")
        assertEquals(enc, same)
        assertEquals(0 to 1, ok2 to bad2)
        // nimic selectat = tot textul
        assertEquals(text, Crypt.decryptAll(Crypt.encryptRange(text, 5, 5, "pw").first, 3, 3, "pw").first)
    }

    @Test fun cryptCommandsAndHistoryPurge() {
        val v = Vault()
        val body = "---\ntags: [a]\n---\n\n# Diary\n\nDear diary, secret."
        v.put("D.md", body)
        // fără selecție se criptează corpul, nu și proprietățile
        val e = run(v, "encrypt_text", mapOf("password" to "pw"), path = "D.md") as Out.Edit
        assertTrue(e.text.startsWith("---\ntags: [a]\n---\n%%enc:v1:"))
        assertFalse(e.text.contains("diary"))
        assertTrue(run(v, "encrypt_text", mapOf("password" to ""), path = "D.md") is Out.Fail)
        assertEquals("@m_password_empty", (run(v, "encrypt_text", mapOf("password" to ""), path = "D.md") as Out.Fail).text)
        // decriptare
        assertEquals("@m_wrong_password", (run(v, "decrypt_text", mapOf("password" to "bad"), path = "D.md", text = e.text) as Out.Fail).text)
        assertEquals("@m_crypt_none", (run(v, "decrypt_text", mapOf("password" to "pw"), path = "D.md") as Out.Fail).text)
        val d = run(v, "decrypt_text", mapOf("password" to "pw"), path = "D.md", text = e.text) as Out.Edit
        assertEquals(body, d.text)
        // selecție
        val sel = run(v, "encrypt_text", mapOf("password" to "pw"), path = "D.md", s = body.indexOf("Dear"), e = body.length) as Out.Edit
        assertTrue(sel.text.contains("Diary\n\n%%enc:v1:"))

        // textul vechi în clar dispare din istoric când nota devine criptată
        v.put("D.md", e.text)
        apply(v, History.onSave(v, "D.md", "plain old", "plain new", today, "09:00"))
        assertEquals(1, History.versions(v, "D.md").size)
        val purge = History.onSave(v, "D.md", body, e.text, today, "12:00")
        assertTrue(purge.write.isEmpty())
        assertEquals(1, purge.delete.size)
        apply(v, purge)
        assertTrue(History.versions(v, "D.md").isEmpty())
    }

    // ---------------------------------------------------------------- blocuri

    @Test fun blocks() {
        val v = Vault()
        val a = "# Alpha\n\nFirst para line\ncontinues here\n\n- item one\n- item two ^k1\n  - child of two\n- item three\n"
        v.put("Alpha.md", a)
        v.put("Beta.md", "See ((k1)) and ((nope)) and `((k1))`.\n\n```\n((k1))\n```\n")
        assertEquals("k1", Blocks.idOf("- item two ^k1"))
        assertNull(Blocks.idOf("no id here"))
        // id deterministic, fără ciocniri
        val i1 = Blocks.newId("Alpha.md\nline", emptySet())
        assertEquals(6, i1.length)
        assertEquals(i1, Blocks.newId("Alpha.md\nline", emptySet()))
        assertTrue(Blocks.newId("Alpha.md\nline", setOf(i1)) != i1)
        assertTrue(i1.all { it.isDigit() || it in 'a'..'z' })
        // linia țintă
        assertEquals(3, Blocks.targetLine(a, a.indexOf("First")))
        assertEquals(6, Blocks.targetLine(a, a.indexOf("- item two")))
        assertNull(Blocks.targetLine(a, a.indexOf("\n\n- item one") + 1))
        assertNull(Blocks.targetLine("---\ntags: [x]\n---\nbody", 5))
        // conținutul blocului: elementul de listă cu subelementele lui
        assertEquals("- item two\n  - child of two", v.block("Alpha.md", "k1"))
        assertEquals("Alpha.md" to "- item two\n  - child of two", Blocks.find(v, "k1"))
        assertNull(Blocks.find(v, "zzz"))
        assertEquals(listOf(Triple("Alpha.md", "k1", "- item two\n  - child of two")), Blocks.search(v, "ITEM two", 5))
        // referințe: cele din cod nu contează
        assertEquals(listOf("k1", "nope"), Blocks.refs(v.text("Beta.md")!!))
        assertEquals("See item two child of two and ((nope)) and `((k1))`.\n\n```\n((k1))\n```\n", Blocks.expand(v, v.text("Beta.md")!!))
        assertEquals("no refs", Blocks.expand(v, "no refs"))
        // verificare
        val chk = Blocks.check(v)
        assertEquals("@t_block_ids|1", (chk.blocks[0] as RB.H).text)
        assertEquals("@t_block_broken|1", (chk.blocks[1] as RB.H).text)
        assertEquals("((nope))", ((chk.blocks[2] as RB.L).items[0]).text)
    }

    @Test fun blockCommands() {
        val v = Vault()
        val a = "# Alpha\n\nFirst para line\ncontinues here\n\n- item two ^k1\n"
        v.put("Alpha.md", a)
        // id nou la sfârșitul paragrafului
        val e = run(v, "block_id", path = "Alpha.md", s = a.indexOf("First") + 3) as Out.Edit
        val id = Regex("""continues here \^([a-z0-9]{6})\n""").find(e.text)!!.groupValues[1]
        assertEquals(6, id.length)
        assertEquals(a.indexOf("First") + 3, e.s)
        assertEquals(e.s, e.e)
        // pe o linie care are deja id se copiază legătura
        val c = run(v, "block_id", path = "Alpha.md", s = a.indexOf("item two")) as Out.Clip
        assertEquals("[[Alpha#^k1]]", c.text)
        assertTrue(run(v, "block_id", path = "Alpha.md", s = a.indexOf("\n\n- item") + 1) is Out.Fail)
        // legătură spre un bloc, după cuvinte
        v.put("Notes.md", "x")
        val l = run(v, "block_link", mapOf("find" to "item two"), path = "Notes.md", text = "x", s = 1) as Out.Edit
        assertEquals("x[[Alpha#^k1]]", l.text)
        val r = run(v, "block_link", mapOf("find" to "item two", "style" to "ref"), path = "Notes.md", text = "x", s = 0, e = 1) as Out.Edit
        assertEquals("((k1))", r.text)
        assertTrue(run(v, "block_link", mapOf("find" to "nothing like it"), path = "Notes.md") is Out.Fail)
        assertTrue(run(v, "block_link", mapOf("find" to ""), path = "Notes.md") is Out.Fail)
        assertTrue((run(v, "block_check") as Out.Show).report.blocks.isNotEmpty())
        assertNotNull(Commands.find("block_id"))
    }

    // ---------------------------------------------------------------- registru

    @Test fun registry() {
        assertEquals(122, Opts.all.size)
        val ids = Opts.all.map { it.id }
        assertEquals(ids.size, ids.toSet().size)
        for (g in listOf("safety", "learn", "cite")) assertTrue(Opts.all.any { it.group == g })
        assertTrue(Opts.groups.containsAll(listOf("safety", "learn", "cite")))
        for (c in Commands.all) if (!c.id.startsWith("act_")) assertTrue("option ${c.opt} of ${c.id}", Opts.byId.containsKey(c.opt))
        val withCmd = listOf("hist_list", "hist_snapshot", "hist_restore", "hist_deleted", "hist_clear", "crypt", "srs_new", "srs_cards", "srs_review", "srs_stats", "srs_reset",
            "bib_import", "bib_cite", "bib_list", "bib_bibliography", "bib_export", "bib_check", "block_id", "block_link", "block_check", "capture", "bookmarks", "searches", "mindmap")
        for (o in withCmd) assertTrue("no command for $o", Commands.all.any { it.opt == o })
        assertEquals(Commands.all.map { it.id }.size, Commands.all.map { it.id }.toSet().size)
        assertTrue(Commands.available(Options(mapOf("crypt" to false)), true).none { it.id == "encrypt_text" })
        assertTrue(Commands.available(Options(), true).any { it.id == "srs_review" })
        assertTrue(Commands.available(Options(), true).none { it.id.startsWith("act_") })
    }
}
