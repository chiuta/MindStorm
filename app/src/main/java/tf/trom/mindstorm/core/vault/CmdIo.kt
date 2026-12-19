package tf.trom.mindstorm.core.vault

/** Importuri (din text lipit sau fișier încărcat în `Ctx.clip`), reparații pentru note venite din alte aplicații și exporturi. */
object CmdIo {
    private fun arg(a: Map<String, String>, k: String): String = (a[k] ?: "").trim()
    private fun yes(a: Map<String, String>, k: String): Boolean = arg(a, k) == "yes"
    private val YN = listOf("no", "yes")

    private fun note(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, true, params, run)) }
    private fun glob(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, false, params, run)) }

    private fun noteName(c: Ctx): String = c.path?.let { Md.baseName(it) } ?: "Vault"

    /** Textul unui export: referințele de bloc `((id))` devin textul blocului, ca documentul să se citească de sine stătător. */
    private fun ex(c: Ctx, t: String): String = Blocks.expand(c.vault, t)

    private fun withClip(c: Ctx, f: (String) -> Out): Out = if (c.clip.isBlank()) Out.Fail("@m_no_clip") else f(c.clip)

    /** Scrie notele importate în dosarul dat, cu nume libere (fără suprascriere). */
    private fun place(c: Ctx, folder: String, notes: List<INote>): Out {
        if (notes.isEmpty()) return Out.Fail("@m_import_none")
        val taken = ArrayList<String>(); val w = ArrayList<Pair<String, String>>()
        for (n in notes) { val p = Names.free(c.vault, n.folder ?: folder.trim().trim('/'), Names.file(n.title), taken); taken.add(p); w.add(p to n.text()) }
        return Out.Put(write = w, open = if (w.size == 1) w[0].first else null, msg = "@m_imported|${w.size}")
    }

    /** Adaugă linii la sfârșitul unei note (o creează dacă lipsește). */
    private fun append(c: Ctx, target: String, lines: List<String>): Out {
        if (lines.isEmpty()) return Out.Fail("@m_import_none")
        val name = Names.file(target.ifEmpty { "Todo" })
        val p = c.vault.resolve(name) ?: Names.path("", name)
        val old = c.vault.text(p)
        val text = (if (old == null) "# $name\n\n" else old.trimEnd('\n') + "\n") + lines.joinToString("\n") + "\n"
        return Out.Put(write = listOf(p to text), open = p, msg = "@m_imported|${lines.size}")
    }

    private fun scopePaths(c: Ctx, a: Map<String, String>): List<String> {
        val s = arg(a, "scope")
        return if (s.isEmpty()) (c.path?.let { listOf(it) } ?: c.vault.paths) else Query.scope(c.vault, s)
    }

    private fun fixText(c: Ctx, a: Map<String, String>, f: (String) -> String): Out {
        val w = Query.scope(c.vault, arg(a, "scope")).mapNotNull { p -> val t = c.vault.text(p) ?: return@mapNotNull null; val n = f(t); if (n != t) p to n else null }
        return if (w.isEmpty()) Out.Msg("@m_nothing_changed") else Out.Put(write = w, msg = "@m_fixed|${w.size}")
    }

    private fun fixPlan(p: Fix.Plan): Out =
        if (p.rename.isEmpty() && p.write.isEmpty()) Out.Msg("@m_nothing_changed") else Out.Put(rename = p.rename, write = p.write, msg = "@m_fixed|${maxOf(p.write.size, p.rename.size)}")

    private fun share(name: String, ext: String, text: String, mime: String): Out = Out.Share(Names.file(name) + "." + ext, text.toByteArray(Charsets.UTF_8), mime)

    private fun page(title: String, lang: String, body: String): String =
        "<!doctype html>\n<html lang=\"${Markup.escape(lang)}\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><title>${Markup.escape(title)}</title><style>${Css.PAGE}</style></head><body>\n<article>\n$body</article>\n</body></html>\n"

    /** Numele de fișier al fiecărei note într-un site: numele notei, cu dosarul în față dacă două note au același nume. */
    fun siteNames(paths: List<String>): Map<String, String> {
        val count = HashMap<String, Int>(); for (p in paths) count.merge(Md.baseName(p).lowercase(), 1, Int::plus)
        val out = LinkedHashMap<String, String>()
        for (p in paths) {
            val base = Md.baseName(p)
            val n = if ((count[base.lowercase()] ?: 0) > 1) p.removeSuffix(".md").replace('/', '-') else base
            out[p] = n.replace(Regex("""\s+"""), "-") + ".html"
        }
        return out
    }

    fun site(v: Vault, paths: List<String>, lang: String, title: String): List<Pair<String, ByteArray>> {
        val names = siteNames(paths)
        val sub = Vault(); for (p in paths) sub.put(p, v.text(p) ?: "")
        val out = ArrayList<Pair<String, ByteArray>>()
        for (p in paths) {
            val o = HtmlOut(sub, p, { names[it] })
            val body = o.blocks(MdDoc.parse(Blocks.expand(v, v.text(p) ?: ""))) + o.footnotes()
            val bl = sub.backlinks(p).map { it.from }.distinct().filter { names.containsKey(it) }
            val back = if (bl.isEmpty()) "" else "<hr/><h4>Backlinks</h4><ul>" + bl.joinToString("") { "<li><a href=\"${Markup.escape(names[it]!!)}\">${Markup.escape(Md.baseName(it))}</a></li>" } + "</ul>\n"
            out.add(Zip.text(names[p]!!, page(Md.baseName(p), lang, "<p><a href=\"index.html\">↑ ${Markup.escape(title)}</a></p>\n" + body + back)))
        }
        val idx = paths.groupBy { it.substringBeforeLast('/', "") }.toSortedMap()
        val list = StringBuilder("<h1>${Markup.escape(title)}</h1>\n")
        for ((d, ps) in idx) {
            if (d.isNotEmpty()) list.append("<h3>${Markup.escape(d)}</h3>\n")
            list.append("<ul>").append(ps.joinToString("") { "<li><a href=\"${Markup.escape(names[it]!!)}\">${Markup.escape(Md.baseName(it))}</a></li>" }).append("</ul>\n")
        }
        out.add(0, Zip.text("index.html", page(title, lang, list.toString())))
        return out
    }

    private fun htmlSource(h: String): Triple<String, String, String> {
        val r = Markup.parse(h, true)
        val src = r.all("link").firstOrNull { it.attr("rel") == "canonical" }?.attr("href").orEmpty().ifEmpty { r.all("meta").firstOrNull { it.attr("property") == "og:url" }?.attr("content").orEmpty() }
        val author = r.all("meta").firstOrNull { it.attr("name") == "author" }?.attr("content").orEmpty()
        return Triple(HtmlMd.title(h), src, author)
    }

    fun add(l: MutableList<Cmd>) {
        // ---------------- importuri ----------------
        glob(l, "import_enex", "imp_enex", { listOf(Param("folder", "Evernote")) }) { c, a -> withClip(c) { place(c, arg(a, "folder"), Enex.parse(it)) } }
        glob(l, "import_opml", "imp_opml", { listOf(Param("folder", "Outlines"), Param("mode", "list", listOf("list", "headings", "notes"))) }) { c, a -> withClip(c) { place(c, arg(a, "folder"), OpmlIn.parse(it, arg(a, "mode"))) } }
        glob(l, "import_csv", "imp_csv", { listOf(Param("folder", "Imported"), Param("mode", "notes", listOf("notes", "table")), Param("title"), Param("body"), Param("name", "Table")) }) { c, a ->
            withClip(c) { place(c, arg(a, "folder"), Csv.import(it, arg(a, "mode"), arg(a, "title"), arg(a, "body"), arg(a, "name").ifEmpty { "Table" })) }
        }
        glob(l, "import_html", "imp_html", { listOf(Param("folder", "Clippings"), Param("name")) }) { c, a ->
            withClip(c) { h ->
                val (t0, src, author) = htmlSource(h)
                val title = arg(a, "name").ifEmpty { t0 }.ifEmpty { "Clipping" }
                val md = HtmlMd.convert(h).trim()
                val props = ArrayList<Pair<String, String>>()
                if (src.isNotEmpty()) props.add("source" to Props.scalar(src))
                if (author.isNotEmpty()) props.add("author" to Props.scalar(author))
                props.add("imported" to c.today)
                place(c, arg(a, "folder"), listOf(INote(title, (if (md.startsWith("# ")) "" else "# $title\n\n") + md, props)))
            }
        }
        glob(l, "import_keep", "imp_keep", { listOf(Param("folder", "Keep"), Param("trashed", "no", YN)) }) { c, a -> withClip(c) { place(c, arg(a, "folder"), Keep.parse(it, yes(a, "trashed"))) } }
        glob(l, "import_todotxt", "imp_todotxt", { listOf(Param("target", "Todo")) }) { c, a -> withClip(c) { append(c, arg(a, "target"), TodoTxt.convert(it)) } }
        glob(l, "import_ics", "imp_ics", { listOf(Param("folder", "Events"), Param("mode", "notes", listOf("notes", "list", "tasks")), Param("target", "Calendar")) }) { c, a ->
            withClip(c) { text ->
                val items = Ics.parse(text)
                when (arg(a, "mode")) {
                    "list" -> {
                        val ev = items.filter { it.kind == "event" }.sortedWith(compareBy({ it.date }, { it.time }))
                        if (ev.isEmpty()) Out.Fail("@m_import_none") else {
                            fun cell(s: String) = s.replace("|", "\\|").replace("\n", " ")
                            val b = StringBuilder("| ${c.tr("@t_col_date")} | ${c.tr("@t_col_time")} | ${c.tr("@t_col_event")} | ${c.tr("@t_col_place")} |\n| --- | --- | --- | --- |\n")
                            for (e in ev) b.append("| ").append(e.date + (if (e.endDate.isNotEmpty() && e.endDate != e.date) " → " + e.endDate else "")).append(" | ").append(e.time).append(" | ").append(cell(e.summary)).append(" | ").append(cell(e.place)).append(" |\n")
                            val name = Names.file(arg(a, "target").ifEmpty { "Calendar" })
                            val p = Names.free(c.vault, arg(a, "folder"), name)
                            Out.Put(write = listOf(p to "# $name\n\n$b"), open = p, msg = "@m_imported|${ev.size}")
                        }
                    }
                    "tasks" -> append(c, arg(a, "target").ifEmpty { "Todo" }, items.filter { it.kind == "todo" && it.summary.isNotEmpty() }.map { "- [" + (if (it.status.uppercase() == "COMPLETED") "x" else " ") + "] " + it.summary + (if (it.date.isNotEmpty()) " 📅 " + it.date else "") })
                    else -> place(c, arg(a, "folder"), items.filter { it.kind == "event" }.map { e ->
                        val props = ArrayList<Pair<String, String>>()
                        props.add("date" to e.date.ifEmpty { c.today })
                        if (e.time.isNotEmpty()) props.add("time" to e.time)
                        if (e.endDate.isNotEmpty() && e.endDate != e.date) props.add("end" to e.endDate)
                        if (e.place.isNotEmpty()) props.add("location" to Props.scalar(e.place))
                        if (e.rrule.isNotEmpty()) props.add("repeat" to Props.scalar(e.rrule))
                        INote((e.date + " " + e.summary).trim(), "# " + e.summary + "\n" + (if (e.desc.isNotBlank()) "\n" + e.desc.trim() + "\n" else ""), props)
                    })
                }
            }
        }
        glob(l, "import_vcard", "imp_vcard", { listOf(Param("folder", "People")) }) { c, a -> withClip(c) { place(c, arg(a, "folder"), VCard.parse(it)) } }
        glob(l, "import_bookmarks", "imp_bookmarks", { listOf(Param("folder", "Bookmarks"), Param("mode", "list", listOf("list", "notes"))) }) { c, a ->
            withClip(c) { h ->
                val ms = Bookmarks.parse(h)
                if (ms.isEmpty()) Out.Fail("@m_import_none")
                else if (arg(a, "mode") == "notes") place(c, arg(a, "folder"), ms.map { m ->
                    val props = ArrayList<Pair<String, String>>(); props.add("url" to Props.scalar(m.url))
                    if (m.added.isNotEmpty()) props.add("added" to m.added)
                    if (m.folder.isNotEmpty()) props.add("tags" to Props.list(m.folder.map { it.trim().replace(Regex("""\s+"""), "-") }.filter { it.isNotEmpty() }))
                    INote(m.title, "# ${m.title}\n\n<${m.url}>\n", props)
                })
                else {
                    val b = StringBuilder("# Bookmarks\n\n")
                    var last: List<String>? = null
                    for (m in ms) {
                        if (m.folder != last) { if (m.folder.isNotEmpty()) b.append("\n## ").append(m.folder.joinToString(" / ")).append("\n\n"); last = m.folder }
                        b.append("- [").append(m.title.replace("]", "\\]")).append("](").append(m.url.replace(" ", "%20").replace(")", "%29")).append(")\n")
                    }
                    place(c, arg(a, "folder"), listOf(INote("Bookmarks", b.toString())))
                }
            }
        }
        glob(l, "import_dayone", "imp_dayone", { emptyList() }) { c, _ ->
            withClip(c) { j ->
                val days = DayOne.parse(j)
                if (days.isEmpty()) Out.Fail("@m_import_none") else {
                    val w = days.map { (d, t) -> val p = Periodic.path(PKind.DAY, d); val old = c.vault.text(p); p to (if (old == null) t + "\n" else old.trimEnd('\n') + "\n\n---\n\n" + t + "\n") }
                    Out.Put(write = w, msg = "@m_imported|${w.size}")
                }
            }
        }

        // ---------------- reparații pentru note aduse din alte aplicații ----------------
        glob(l, "fix_notion", "fix_notion", { listOf(Param("scope")) }) { c, a -> fixPlan(Fix.notion(c.vault, Query.scope(c.vault, arg(a, "scope")))) }
        glob(l, "fix_roam", "fix_roam", { listOf(Param("scope"), Param("dates", "yes", YN.reversed())) }) { c, a -> fixText(c, a) { Fix.roam(it, yes(a, "dates")) } }
        glob(l, "fix_logseq", "fix_logseq", { listOf(Param("scope"), Param("dates", "yes", YN.reversed())) }) { c, a ->
            val taken = HashSet<String>(); val ren = ArrayList<Pair<String, String>>(); val wr = ArrayList<Pair<String, String>>()
            val ps = Query.scope(c.vault, arg(a, "scope"))
            for (p in c.vault.paths) if (p !in ps) taken.add(p.lowercase())
            for (p in ps.sorted()) {
                var np = Fix.logseqPath(p)
                if (np != p && np.lowercase() in taken) { val b = np.removeSuffix(".md"); var i = 2; while ("$b $i.md".lowercase() in taken) i++; np = "$b $i.md" }
                taken.add(np.lowercase())
                val t = c.vault.text(p) ?: continue; val n = Fix.logseq(t, yes(a, "dates"))
                if (np != p) ren.add(p to np)
                if (n != t) wr.add(np to n)
            }
            fixPlan(Fix.Plan(ren, wr))
        }
        glob(l, "fix_joplin", "fix_joplin", { listOf(Param("scope")) }) { c, a -> fixPlan(Fix.joplin(c.vault, Query.scope(c.vault, arg(a, "scope")))) }
        glob(l, "fix_bear", "fix_bear", { listOf(Param("scope")) }) { c, a -> fixText(c, a) { Fix.bear(it) } }
        glob(l, "fix_zettlr", "fix_zettlr", { listOf(Param("scope")) }) { c, a -> fixPlan(Fix.zettlr(c.vault, Query.scope(c.vault, arg(a, "scope")))) }
        glob(l, "fix_foam", "fix_foam", { listOf(Param("scope")) }) { c, a -> fixText(c, a) { if (it.contains("[//begin]:")) Fix.foam(it) else it } }

        // ---------------- exporturi ----------------
        glob(l, "export_opml", "exp_opml", { listOf(Param("scope")) }) { c, a ->
            val ps = scopePaths(c, a)
            if (ps.isEmpty()) Out.Msg("@m_no_notes") else {
                val single = ps.size == 1 && c.path == ps[0] && arg(a, "scope").isEmpty()
                val notes = ps.map { Md.baseName(it) to ex(c, if (it == c.path) c.text else c.vault.text(it) ?: "") }
                share(if (single) noteName(c) else arg(a, "scope").ifEmpty { "Vault" }.trim('"', '/', '#'), "opml", Opml.fromNotes(if (single) noteName(c) else "Vault", notes, !single), "text/x-opml")
            }
        }
        note(l, "export_html", "exp_html", { emptyList() }) { c, _ ->
            val o = HtmlOut(c.vault, c.path, { null })
            val body = o.blocks(MdDoc.parse(ex(c, c.text))) + o.footnotes()
            share(noteName(c), "html", page(noteName(c), c.lang, body), "text/html")
        }
        glob(l, "export_site", "exp_site", { listOf(Param("scope")) }) { c, a ->
            val ps = Query.scope(c.vault, arg(a, "scope"))
            if (ps.isEmpty()) Out.Msg("@m_no_notes") else Out.Share("site.zip", Zip.store(site(c.vault, ps, c.lang, arg(a, "scope").ifEmpty { "Vault" }.trim('"', '/'))), "application/zip")
        }
        note(l, "export_slides", "exp_slides", { emptyList() }) { c, _ -> share(noteName(c) + " slides", "html", Slides.html(ex(c, c.text), c.vault, c.path, noteName(c), c.lang), "text/html") }
        note(l, "export_docx", "exp_docx", { emptyList() }) { c, _ -> Out.Share(Names.file(noteName(c)) + ".docx", Docx.build(ex(c, c.text), noteName(c), c.lang), "application/vnd.openxmlformats-officedocument.wordprocessingml.document") }
        glob(l, "export_epub", "exp_epub", { listOf(Param("scope"), Param("title"), Param("author")) }) { c, a ->
            val s = arg(a, "scope")
            val ps: List<String> = when {
                s.isEmpty() -> c.path?.let { listOf(it) } ?: c.vault.paths
                s == "links" -> c.path?.let { idx -> Md.parse(c.text).links.filter { !it.embed }.mapNotNull { c.vault.resolve(it.target, idx) }.distinct() } ?: emptyList()
                else -> Query.scope(c.vault, s)
            }
            if (ps.isEmpty()) Out.Msg("@m_no_notes") else {
                val title = arg(a, "title").ifEmpty { if (s.isEmpty() || s == "links") noteName(c) else s.trim('"', '/', '#') }
                val ch = ps.map { p -> Epub.Ch(p, Md.titleOf(p, if (p == c.path) c.text else c.vault.text(p) ?: ""), ex(c, if (p == c.path) c.text else c.vault.text(p) ?: "")) }
                Out.Share(Names.file(title) + ".epub", Epub.build(title, c.lang, arg(a, "author"), c.today, ch), "application/epub+zip")
            }
        }
        note(l, "export_latex", "exp_latex", { emptyList() }) { c, _ -> share(noteName(c), "tex", Latex.document(ex(c, c.text), noteName(c), c.lang), "application/x-tex") }
        glob(l, "export_csv", "exp_csv", { listOf(Param("scope"), Param("cols"), Param("filter"), Param("sort"), Param("delim", "comma", listOf("comma", "semicolon", "tab"))) }) { c, a ->
            val m = mapOf("scope" to arg(a, "scope"), "cols" to arg(a, "cols"), "filter" to arg(a, "filter"), "sort" to arg(a, "sort"))
            val env = Env(c.vault, c.today, c.lang)
            var cols = Views.cols(m)
            val paths: List<String> = try { Views.select(c.vault, m, env, Views.shown(cols)) } catch (e: FormulaError) { return@glob Out.Fail("@m_bad_formula|" + Views.arg(e.message ?: "")) }
            if (paths.isEmpty()) Out.Msg("@m_no_notes") else {
                if (cols.isEmpty()) {
                    val keys = LinkedHashSet<String>(); for (p in paths) c.vault.info(p)?.props?.keys?.let { keys.addAll(it) }
                    cols = (listOf("file.path") + keys).map { Views.parseCol(it) }
                }
                val d = when (arg(a, "delim")) { "semicolon" -> ';'; "tab" -> '\t'; else -> ',' }
                val head = cols.map { if (it.label.startsWith("@")) c.tr(it.label) else it.label }
                val rows = paths.map { p -> cols.map { Fields.show(Views.cell(it, p, env)) } }
                Out.Share(Names.file(arg(a, "scope").ifEmpty { "Vault" }.trim('"', '/', '#')) + (if (d == '\t') ".tsv" else ".csv"), ("\uFEFF" + Csv.format(listOf(head) + rows, d)).toByteArray(Charsets.UTF_8), if (d == '\t') "text/tab-separated-values" else "text/csv")
            }
        }
        glob(l, "export_json", "exp_json", { listOf(Param("scope"), Param("text", "yes", YN.reversed())) }) { c, a ->
            val ps = Query.scope(c.vault, arg(a, "scope"))
            if (ps.isEmpty()) Out.Msg("@m_no_notes") else share(arg(a, "scope").ifEmpty { "Vault" }.trim('"', '/', '#'), "json", Export.json(c.vault, ps, yes(a, "text")), "application/json")
        }
        glob(l, "export_ics", "exp_ics", { listOf(Param("scope"), Param("date", "date"), Param("end", "end"), Param("tasks", "yes", YN.reversed())) }) { c, a ->
            val ps = Query.scope(c.vault, arg(a, "scope"))
            val dk = arg(a, "date").ifEmpty { "date" }; val ek = arg(a, "end").ifEmpty { "end" }
            val events = ArrayList<Triple<String, String, String>>()
            for (p in ps) {
                val props = c.vault.info(p)?.props ?: continue
                val s = props.entries.firstOrNull { it.key.equals(dk, true) }?.value?.toString() ?: continue
                val st = Iso.parse(s); if (st.first.isEmpty()) continue
                val e = props.entries.firstOrNull { it.key.equals(ek, true) }?.value?.toString().orEmpty()
                events.add(Triple(Md.baseName(p), s, e))
            }
            val todos = if (yes(a, "tasks")) TaskParse.all(c.vault).filter { it.path in ps && it.date != null }.map { Triple(it.desc, it.date!!, it.isDone) } else emptyList()
            if (events.isEmpty() && todos.isEmpty()) Out.Msg("@m_no_dates") else Out.Share("calendar.ics", Ics.build(events, todos, c.today, arg(a, "scope").ifEmpty { "Vault" }.trim('"', '/', '#')).toByteArray(Charsets.UTF_8), "text/calendar")
        }
        note(l, "export_txt", "exp_txt", { emptyList() }) { c, _ -> share(noteName(c), "txt", Text.render(ex(c, c.text)), "text/plain") }
        glob(l, "export_markdown", "exp_markdown", { listOf(Param("scope"), Param("props", "yes", YN.reversed())) }) { c, a ->
            val ps = scopePaths(c, a)
            if (ps.isEmpty()) Out.Msg("@m_no_notes")
            else if (ps.size == 1) share(Md.baseName(ps[0]), "md", Export.standard(ex(c, if (ps[0] == c.path) c.text else c.vault.text(ps[0]) ?: ""), yes(a, "props")), "text/markdown")
            else Out.Share("notes.zip", Zip.store(ps.map { Zip.text(it, Export.standard(ex(c, c.vault.text(it) ?: ""), yes(a, "props"))) }), "application/zip")
        }
        note(l, "compile_draft", "compile", { listOf(Param("titles", "yes", YN.reversed()), Param("shift", "0", listOf("0", "1", "2", "3")), Param("sep", "rule", listOf("none", "rule", "pagebreak")), Param("folder", "Compiled")) }) { c, a ->
            val idx = c.path
            if (idx == null) Out.Fail("@m_no_note") else {
                val (order, text) = Export.compile(c.vault.also { it.put(idx, c.text) }, idx, yes(a, "titles"), arg(a, "shift").toIntOrNull() ?: 0, arg(a, "sep"), c.today)
                if (order.isEmpty()) Out.Msg("@m_no_links") else {
                    val p = Names.free(c.vault, arg(a, "folder"), Names.file(Md.baseName(idx)))
                    Out.Put(write = listOf(p to text), open = p, msg = "@m_compiled|${order.size}")
                }
            }
        }
    }
}
