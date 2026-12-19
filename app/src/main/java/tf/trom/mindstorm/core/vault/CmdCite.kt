package tf.trom.mindstorm.core.vault

/** Bibliografie: surse din BibTeX, citări `[@cheie]`, listă de referințe în patru stiluri, export `.bib`, verificări. */
object CmdCite {
    private val YESNO = listOf("no", "yes")
    private val noParams: (Ctx) -> List<Param> = { emptyList() }
    private fun note(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, true, params, run)) }
    private fun glob(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, false, params, run)) }
    private fun arg(a: Map<String, String>, k: String): String = (a[k] ?: "").trim()

    private fun fileName(key: String): String = key.replace(Regex("""[\\/:*?"<>|]"""), "_")

    fun add(l: MutableList<Cmd>) {
        glob(l, "bib_import", "bib_import", { listOf(Param("folder", "Sources")) }) { c, a ->
            if (c.clip.isBlank()) return@glob Out.Fail("@m_no_clip")
            val es = Bib.parse(c.clip)
            if (es.isEmpty()) return@glob Out.Fail("@m_import_none")
            val have = Bib.sources(c.vault).keys.toMutableSet()
            val folder = arg(a, "folder").trim('/')
            val w = ArrayList<Pair<String, String>>()
            var skipped = 0
            for (e in es) {
                val p = (if (folder.isEmpty()) "" else "$folder/") + fileName(e.key) + ".md"
                if (e.key in have || c.vault.text(p) != null || w.any { it.first == p }) { skipped++; continue }
                have.add(e.key)
                w.add(p to Bib.note(e))
            }
            Out.Put(write = w, msg = "@m_bib_imported|${w.size}|$skipped")
        }

        note(l, "bib_cite", "bib_cite", { listOf(Param("find"), Param("mode", "pandoc", listOf("pandoc", "intext")), Param("style", "apa", Bib.styles)) }) { c, a ->
            val words = arg(a, "find").lowercase().split(Regex("""\s+""")).filter { it.isNotEmpty() }
            if (words.isEmpty()) return@note Out.Fail("@m_no_find")
            val hit = Bib.sources(c.vault).values.map { it.second }.sortedBy { it.key }.firstOrNull { e ->
                val hay = (e.key + " " + e.f("author") + " " + e.f("title") + " " + e.f("year")).lowercase()
                words.all { hay.contains(it) }
            } ?: return@note Out.Fail("@m_bib_nomatch")
            val ins = if (arg(a, "mode") == "intext") Bib.inText(hit, arg(a, "style").ifEmpty { "apa" }, 0) else "[@${hit.key}]"
            Out.Edit(c.text.substring(0, c.s) + ins + c.text.substring(c.e), c.s + ins.length, c.s + ins.length)
        }

        glob(l, "bib_list", "bib_list", noParams) { c, _ -> Out.Show(Bib.listReport(c.vault)) }

        note(l, "bib_bibliography", "bib_bibliography", { listOf(Param("style", "apa", Bib.styles), Param("title", "References"), Param("render", "no", YESNO)) }) { c, a ->
            val style = arg(a, "style").ifEmpty { "apa" }
            if (Bib.cited(c.text).isEmpty()) return@note Out.Fail("@m_bib_nocite")
            val (t, missing) = Bib.apply(c.vault, c.text, style, arg(a, "title").ifEmpty { "References" }, arg(a, "render") == "yes")
            if (t == c.text) Out.Fail(if (missing.isNotEmpty()) "@m_bib_nomatch" else "@m_nothing_changed") else Out.Edit(t, c.s.coerceAtMost(t.length), c.e.coerceAtMost(t.length))
        }

        glob(l, "bib_export", "bib_export", { listOf(Param("scope", "all", listOf("all", "cited"))) }) { c, a ->
            val src = Bib.sources(c.vault)
            val es = if (arg(a, "scope") == "cited" && c.path != null) Bib.cited(c.text).mapNotNull { src[it]?.second } else src.values.map { it.second }
            if (es.isEmpty()) Out.Fail("@m_bib_none") else Out.Share("library.bib", Bib.toBib(es).toByteArray(Charsets.UTF_8), "application/x-bibtex")
        }

        glob(l, "bib_check", "bib_check", noParams) { c, _ -> Out.Show(Bib.check(c.vault)) }
    }
}
