package tf.trom.mindstorm.core.vault

/** Comenzile care lucrează pe tot vault-ul: etichete, separarea și îmbinarea notelor, dosare, proprietăți în masă, redenumiri, legături automate. */
object CmdOps {
    private val noParams: (Ctx) -> List<Param> = { emptyList() }
    private val LEAVE = listOf("link", "embed", "none")
    private val YESNO = listOf("no", "yes")

    private fun note(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, true, params, run)) }
    private fun glob(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, false, params, run)) }

    /** Scrie notele schimbate; dacă nu s-a schimbat nimic, spune asta. */
    private fun done(w: Map<String, String>, msg: String): Out = if (w.isEmpty()) Out.Msg("@m_nothing_changed") else Out.Put(write = w.toList(), msg = msg)

    private fun arg(a: Map<String, String>, k: String): String = (a[k] ?: "").trim()

    /** Textul nou al notei deschise, cu cursorul mutat cu cât s-a schimbat lungimea (proprietățile sunt înaintea cursorului). */
    private fun edited(c: Ctx, nt: String): Out {
        if (nt == c.text) return Out.Msg("@m_nothing_changed")
        val d = nt.length - c.text.length
        return Out.Edit(nt, (c.s + d).coerceIn(0, nt.length), (c.e + d).coerceIn(0, nt.length))
    }

    private fun title(c: Ctx): String = Md.baseName(c.path ?: "")

    /** Primul rând al unui text, fără semne de formatare, ca titlu de notă. */
    private fun titleOf(s: String): String {
        val line = s.split("\n").firstOrNull { it.isNotBlank() } ?: ""
        val t = line.trim().replace(Regex("""^(#{1,6}\s+|[-*+]\s+(\[.]\s+)?|>\s*|\d+[.)]\s+)"""), "")
            .replace(Regex("""\[\[([^\]|]*)(\|([^\]]*))?]]""")) { m -> m.groupValues[3].ifEmpty { m.groupValues[1] } }
            .replace(Regex("""[*_`~=]+"""), "")
        return Names.file(t.take(60))
    }

    private fun titleCase(n: String): String = n.split(" ").joinToString(" ") { w -> w.lowercase().replaceFirstChar { it.uppercase() } }

    /** Blocul gestionat de aplicație dintr-o notă (între marcajele `%% nume:start %%` și `%% nume:end %%`). */
    private fun managed(existing: String?, head: String, name: String, body: String): String {
        val a = "%% $name:start %%"; val b = "%% $name:end %%"
        val block = "$a\n$body\n$b"
        if (existing == null) return "# $head\n\n$block\n"
        val i = existing.indexOf(a); val j = existing.indexOf(b)
        if (i >= 0 && j > i) return existing.substring(0, i) + block + existing.substring(j + b.length)
        return existing.trimEnd() + "\n\n" + block + "\n"
    }

    private fun linkLine(v: Vault, p: String): String = "- [[" + AutoLink.target(v, p) + "]]"

    private fun folderBody(v: Vault, folder: String, self: String): String {
        val kids = v.paths.filter { Names.folder(it) == folder && it != self }.sortedBy { Md.baseName(it).lowercase() }
        val prefix = if (folder.isEmpty()) "" else "$folder/"
        val subs = v.paths.filter { it.startsWith(prefix) && Names.folder(it) != folder }
            .map { it.substring(prefix.length).substringBefore('/') }.distinct().sortedBy { it.lowercase() }
        val out = ArrayList<String>()
        for (k in kids) out.add(linkLine(v, k))
        for (s in subs) {
            val fn = prefix + s + "/" + s + ".md"
            val tg = AutoLink.target(v, fn)
            out.add(if (v.text(fn) == null) "- 📁 $s" else if (tg == s) "- 📁 [[$s]]" else "- 📁 [[$tg|$s]]")
        }
        return out.joinToString("\n")
    }

    private fun propStrings(x: Any?): List<String> = when (x) {
        null -> emptyList()
        is List<*> -> x.map { propOne(it) }
        else -> listOf(propOne(x))
    }

    private fun propOne(x: Any?): String = when (x) {
        is Double -> if (x == Math.floor(x) && !x.isInfinite()) x.toLong().toString() else x.toString()
        else -> x.toString()
    }

    private fun yamlValue(v: String): String = if (v.trim().startsWith("[")) v.trim() else Props.scalar(v)

    /** Redenumiri pentru [scope] după [f] (nume vechi → nume nou); sare peste ce ar lovi o cale existentă. Întoarce (perechi, sărite). */
    private fun renames(c: Ctx, scope: List<String>, f: (String, String) -> String?): Pair<List<Pair<String, String>>, Int> {
        val count = HashMap<String, Int>()
        for (p in c.vault.paths) count[p.lowercase()] = (count[p.lowercase()] ?: 0) + 1
        val out = ArrayList<Pair<String, String>>()
        var skipped = 0
        for (p in scope) {
            val old = Md.baseName(p)
            val nn = f(old, p)?.let { Names.file(it) } ?: continue
            if (nn == old) continue
            val np = Names.path(Names.folder(p), nn)
            val self = if (np.lowercase() == p.lowercase()) 1 else 0
            if ((count[np.lowercase()] ?: 0) - self > 0) { skipped++; continue }
            count[p.lowercase()] = (count[p.lowercase()] ?: 1) - 1
            count[np.lowercase()] = (count[np.lowercase()] ?: 0) + 1
            out.add(p to np)
        }
        return out to skipped
    }

    private fun renamed(r: Pair<List<Pair<String, String>>, Int>): Out =
        if (r.first.isEmpty() && r.second == 0) Out.Msg("@m_nothing_changed") else Out.Put(rename = r.first, msg = "@m_renamed|${r.first.size}|${r.second}")

    fun add(l: MutableList<Cmd>) {
        // ---- etichete ----
        glob(l, "tag_rename", "tag_ops", { listOf(Param("from"), Param("to")) }) { c, a ->
            val f = TagOps.norm(arg(a, "from"))
            if (f.isEmpty()) Out.Fail("@m_no_tag") else { val w = TagOps.renameAll(c.vault, c.vault.paths, f, arg(a, "to")); done(w, "@m_tags_changed|${w.size}") }
        }
        glob(l, "tag_remove", "tag_ops", { listOf(Param("tag")) }) { c, a ->
            val f = TagOps.norm(arg(a, "tag"))
            if (f.isEmpty()) Out.Fail("@m_no_tag") else { val w = TagOps.renameAll(c.vault, c.vault.paths, f, ""); done(w, "@m_tags_changed|${w.size}") }
        }
        glob(l, "tag_merge", "tag_ops", { listOf(Param("tags"), Param("into")) }) { c, a ->
            val from = arg(a, "tags").split(",", " ").map { TagOps.norm(it) }.filter { it.isNotEmpty() }
            val into = TagOps.norm(arg(a, "into"))
            if (from.isEmpty() || into.isEmpty()) Out.Fail("@m_no_tag") else {
                val w = LinkedHashMap<String, String>()
                for (p in c.vault.paths) {
                    val t0 = c.vault.text(p) ?: continue
                    var t = t0
                    for (f in from) t = TagOps.rename(t, f, into)
                    if (t != t0) w[p] = t
                }
                done(w, "@m_tags_changed|${w.size}")
            }
        }
        glob(l, "tag_add", "tag_ops", { listOf(Param("tag"), Param("scope")) }) { c, a ->
            val t = TagOps.norm(arg(a, "tag"))
            if (t.isEmpty()) Out.Fail("@m_no_tag") else {
                val w = LinkedHashMap<String, String>()
                for (p in Query.scope(c.vault, arg(a, "scope"))) { val x = c.vault.text(p) ?: continue; val y = TagOps.add(x, t); if (x != y) w[p] = y }
                done(w, "@m_tags_changed|${w.size}")
            }
        }
        note(l, "tag_add_note", "tag_ops", { listOf(Param("tag")) }) { c, a ->
            val t = TagOps.norm(arg(a, "tag"))
            if (t.isEmpty()) Out.Fail("@m_no_tag") else edited(c, TagOps.add(c.text, t))
        }

        // ---- panou de etichete ----
        glob(l, "tags_report", "tag_pane", noParams) { c, _ ->
            val counts = c.vault.tagCounts()
            val items = counts.entries.map { (k, n) ->
                val depth = k.count { it == '/' }
                RItem("\u2003".repeat(depth) + "#" + k.substringAfterLast('/'), sub = n.toString(), act = Act("tag_notes", mapOf("tag" to k)))
            }
            Out.Show(Report("@c_tags_report", listOf(RB.H("@t_tags_n|${counts.size}"), RB.L(items))))
        }
        glob(l, "tag_notes", "tag_pane", { listOf(Param("tag")) }) { c, a ->
            val t = TagOps.norm(arg(a, "tag"))
            val ps = c.vault.withTag(t)
            Out.Show(Report("@c_tag_notes", listOf(RB.H("#$t"), if (ps.isEmpty()) RB.H("@t_nothing_here") else RB.L(ps.map { RItem(Md.baseName(it), path = it, sub = Names.folder(it)) }))))
        }
        glob(l, "tag_cloud", "tag_pane", noParams) { c, _ ->
            val top = c.vault.tagCounts().entries.sortedWith(compareBy({ -it.value }, { it.key })).take(100)
            val mx = top.maxOfOrNull { it.value } ?: 1
            val rows = top.map { (k, n) -> listOf("#$k", n.toString(), "█".repeat(Math.max(1, Math.round(n * 20.0 / mx).toInt()))) }
            Out.Show(Report("@c_tag_cloud", listOf(RB.T(listOf("@t_col_tag", "@t_col_notes", "@t_col_bar"), rows))))
        }

        // ---- separarea notei ----
        note(l, "split_headings", "note_split", { listOf(Param("level", "2"), Param("leave", "link", LEAVE)) }) { c, a ->
            val lvl = (arg(a, "level").toIntOrNull() ?: 2).coerceIn(1, 6)
            val mode = arg(a, "leave").ifEmpty { "link" }
            val hs = Md.parse(c.text).headings
            val lines = c.text.split("\n")
            val secs = hs.indices.filter { hs[it].level == lvl }.mapNotNull { i -> Sections.range(c.text, i)?.let { i to it } }
            if (secs.isEmpty()) Out.Fail("@m_no_headings") else {
                val folder = Names.folder(c.path ?: "")
                val writes = ArrayList<Pair<String, String>>()
                val taken = ArrayList<String>()
                val out = ArrayList<String>()
                var pos = 0
                for ((i, r) in secs) {
                    out.addAll(lines.subList(pos, r.first))
                    val p = Names.free(c.vault, folder, Names.file(hs[i].text), taken); taken.add(p)
                    writes.add(p to Sections.promote(lines.subList(r.first, r.second)).joinToString("\n").trimEnd() + "\n")
                    val lv = Sections.leave(mode, Md.baseName(p))
                    if (lv.isNotEmpty()) out.add(lv)
                    pos = r.second
                }
                out.addAll(lines.subList(pos, lines.size))
                writes.add(c.path!! to out.joinToString("\n"))
                Out.Put(write = writes, msg = "@m_split|${secs.size}")
            }
        }

        // ---- extragere și mutare ----
        note(l, "extract_selection", "note_extract", { listOf(Param("title"), Param("leave", "link", LEAVE)) }) { c, a ->
            if (c.s == c.e) Out.Fail("@m_no_selection") else {
                val sel = c.text.substring(c.s, c.e)
                val name = Names.file(arg(a, "title").ifEmpty { titleOf(sel) })
                val p = Names.free(c.vault, Names.folder(c.path ?: ""), name)
                val nt = c.text.substring(0, c.s) + Sections.leave(arg(a, "leave").ifEmpty { "link" }, Md.baseName(p)) + c.text.substring(c.e)
                Out.Put(write = listOf(p to sel.trim('\n') + "\n", c.path!! to nt), msg = "@m_extracted|${Md.baseName(p)}")
            }
        }
        note(l, "extract_heading", "note_extract", { listOf(Param("leave", "link", LEAVE)) }) { c, a ->
            val i = Sections.at(c.text, Sections.lineOf(c.text, c.s))
            val r = if (i == null) null else Sections.range(c.text, i)
            if (i == null || r == null) Out.Fail("@m_no_heading") else {
                val h = Md.parse(c.text).headings[i]
                val lines = c.text.split("\n")
                val p = Names.free(c.vault, Names.folder(c.path ?: ""), Names.file(h.text))
                val lv = Sections.leave(arg(a, "leave").ifEmpty { "link" }, Md.baseName(p))
                val rest = lines.subList(0, r.first) + (if (lv.isEmpty()) emptyList() else listOf(lv)) + lines.subList(r.second, lines.size)
                Out.Put(write = listOf(p to Sections.promote(lines.subList(r.first, r.second)).joinToString("\n").trimEnd() + "\n", c.path!! to rest.joinToString("\n")), msg = "@m_extracted|${Md.baseName(p)}")
            }
        }
        // mută o bucată (secțiunea de la cursor sau selecția) la sfârșitul altei note; dacă nota nu există, o creează
        fun moveTo(c: Ctx, a: Map<String, String>, chunk: String, heading: String?, from: IntRange, whole: (String) -> String): Out {
            val to = arg(a, "to")
            if (to.isEmpty()) return Out.Fail("@m_no_target")
            val tp = c.vault.resolve(to, c.path) ?: Names.free(c.vault, Names.folder(c.path ?: ""), Names.file(to))
            if (tp == c.path) return Out.Fail("@m_no_target")
            val old = c.vault.text(tp)
            val nt = if (old == null) chunk.trim('\n') + "\n" else old.trimEnd() + "\n\n" + chunk.trim('\n') + "\n"
            val mode = arg(a, "leave").ifEmpty { "none" }
            val lv = Sections.leave(mode, Md.baseName(tp) + (if (heading != null && mode != "none") "#$heading" else ""))
            return Out.Put(write = listOf(tp to nt, c.path!! to whole(lv)), msg = "@m_moved|${Md.baseName(tp)}")
        }
        note(l, "move_heading", "note_extract", { listOf(Param("to"), Param("leave", "none", LEAVE)) }) { c, a ->
            val i = Sections.at(c.text, Sections.lineOf(c.text, c.s))
            val r = if (i == null) null else Sections.range(c.text, i)
            if (i == null || r == null) Out.Fail("@m_no_heading") else {
                val h = Md.parse(c.text).headings[i]
                val lines = c.text.split("\n")
                moveTo(c, a, lines.subList(r.first, r.second).joinToString("\n"), h.text, r.first..r.second) { lv ->
                    (lines.subList(0, r.first) + (if (lv.isEmpty()) emptyList() else listOf(lv)) + lines.subList(r.second, lines.size)).joinToString("\n")
                }
            }
        }
        note(l, "move_selection", "note_extract", { listOf(Param("to"), Param("leave", "none", LEAVE)) }) { c, a ->
            if (c.s == c.e) Out.Fail("@m_no_selection")
            else moveTo(c, a, c.text.substring(c.s, c.e), null, c.s..c.e) { lv -> c.text.substring(0, c.s) + lv + c.text.substring(c.e) }
        }

        // ---- îmbinare ----
        note(l, "note_merge", "note_merge", { listOf(Param("into"), Param("heading", "yes", YESNO)) }) { c, a ->
            val src = c.path!!
            val tp = c.vault.resolve(arg(a, "into"), src)
            if (arg(a, "into").isEmpty() || tp == null || tp == src) Out.Fail("@m_no_target") else {
                val body = Md.body(c.text).trim('\n')
                val add = (if (arg(a, "heading") == "no") "" else "## " + title(c) + "\n\n") + body
                var merged = (c.vault.text(tp) ?: "").trimEnd() + "\n\n" + add.trim('\n') + "\n"
                for (al in Props.items(c.text, "aliases")) merged = Props.addItem(merged, "aliases", al)
                merged = Links.strip(merged, c.vault.linkNames(src))
                val w = LinkedHashMap<String, String>()
                for ((p, t) in c.vault.retarget(src, tp)) if (p != tp) w[p] = t
                w[tp] = merged
                Out.Put(write = w.toList(), delete = listOf(src), open = tp, msg = "@m_merged|${Md.baseName(tp)}")
            }
        }
        glob(l, "merge_notes", "note_merge", { listOf(Param("scope"), Param("into"), Param("delete", "no", YESNO)) }) { c, a ->
            val ps = Query.scope(c.vault, arg(a, "scope"))
            val name = Names.file(arg(a, "into"))
            if (arg(a, "scope").isEmpty() || arg(a, "into").isEmpty() || ps.isEmpty()) Out.Fail("@m_no_target") else {
                val np = Names.free(c.vault, "", name)
                val srcNames = HashSet<String>()
                for (p in ps) srcNames.addAll(c.vault.linkNames(p))
                val sb = StringBuilder("# " + Md.baseName(np) + "\n")
                for (p in ps) sb.append("\n## ").append(Md.baseName(p)).append("\n\n").append(Md.body(c.vault.text(p) ?: "").trim('\n')).append("\n")
                val del = arg(a, "delete") == "yes"
                val merged = if (del) Links.strip(sb.toString(), srcNames) else sb.toString()
                val writes = LinkedHashMap<String, String>()
                if (del) {
                    val shadow = Vault()
                    for (p in c.vault.paths) shadow.put(p, c.vault.text(p) ?: "")
                    shadow.put(np, merged)
                    for (p in ps) { for ((q, t) in shadow.retarget(p, np)) { shadow.put(q, t); writes[q] = t }; shadow.remove(p) }
                    for (p in ps) writes.remove(p)
                }
                writes[np] = merged
                Out.Put(write = writes.toList(), delete = if (del) ps else emptyList(), open = np, msg = "@m_merged|${Md.baseName(np)}")
            }
        }

        // ---- operații pe notă ----
        note(l, "note_duplicate", "note_ops", noParams) { c, _ ->
            val p = Names.free(c.vault, Names.folder(c.path ?: ""), title(c) + " copy")
            Out.Put(write = listOf(p to c.text), open = p, msg = "@m_created|${Md.baseName(p)}")
        }
        note(l, "note_move", "note_ops", { c -> listOf(Param("folder", Names.folder(c.path ?: ""))) }) { c, a ->
            val np = Names.path(arg(a, "folder"), title(c))
            if (np == c.path) Out.Msg("@m_nothing_changed")
            else if (c.vault.paths.any { it.lowercase() == np.lowercase() }) Out.Fail("@m_exists")
            else Out.Put(rename = listOf(c.path!! to np), open = np, msg = "@m_moved|$np")
        }
        note(l, "note_delete_clean", "note_ops", { listOf(Param("confirm", "no", YESNO)) }) { c, a ->
            if (arg(a, "confirm") != "yes") Out.Fail("@m_confirm") else {
                val src = c.path!!
                val names = c.vault.linkNames(src)
                val w = LinkedHashMap<String, String>()
                for (p in c.vault.paths) { if (p == src) continue; val t = c.vault.text(p) ?: continue; val n = Links.strip(t, names); if (n != t) w[p] = n }
                Out.Put(write = w.toList(), delete = listOf(src), msg = "@m_deleted|" + title(c))
            }
        }
        glob(l, "note_random", "note_ops", { listOf(Param("scope")) }) { c, a ->
            val ps = Query.scope(c.vault, arg(a, "scope"))
            if (ps.isEmpty()) Out.Fail("@m_no_notes") else {
                var seed = 0
                for ((i, ch) in (c.today + c.time).withIndex()) seed += ch.code * (i + 1)
                Out.Put(open = ps[Math.floorMod(seed, ps.size)])
            }
        }

        // ---- Zettelkasten ----
        fun stamp(c: Ctx): String = c.today.replace("-", "") + c.time.replace(":", "")
        glob(l, "zettel_new", "zettel", { listOf(Param("title"), Param("folder")) }) { c, a ->
            val name = Names.file(arg(a, "title"))
            val p = c.vault.zettelPath(stamp(c), name, arg(a, "folder"))
            if (arg(a, "title").isEmpty()) Out.Fail("@m_no_title")
            else if (c.vault.text(p) != null) Out.Fail("@m_exists")
            else Out.Put(write = listOf(p to "# $name\n\n"), open = p, msg = "@m_created|${Md.baseName(p)}")
        }
        note(l, "zettel_id", "zettel", noParams) { c, _ ->
            val n = title(c)
            if (Regex("""^\d{12} """).containsMatchIn(n)) Out.Fail("@m_has_id") else {
                val np = c.vault.zettelPath(stamp(c), n, Names.folder(c.path ?: ""))
                if (c.vault.text(np) != null) Out.Fail("@m_exists") else Out.Put(rename = listOf(c.path!! to np), open = np, msg = "@m_moved|$np")
            }
        }

        // ---- note-dosar și hărți de conținut ----
        glob(l, "folder_note", "folder_notes", { c -> listOf(Param("folder", Names.folder(c.path ?: ""))) }) { c, a ->
            val f = arg(a, "folder").trim('/')
            val name = if (f.isEmpty()) "Index" else f.substringAfterLast('/')
            val p = Names.path(f, name)
            val body = folderBody(c.vault, f, p)
            Out.Put(write = listOf(p to managed(c.vault.text(p), name, "index", body)), open = p, msg = "@m_created|$name")
        }
        glob(l, "moc_tag", "folder_notes", { listOf(Param("tag"), Param("title")) }) { c, a ->
            val t = TagOps.norm(arg(a, "tag"))
            if (t.isEmpty()) Out.Fail("@m_no_tag") else {
                val name = Names.file(arg(a, "title").ifEmpty { "MOC " + t.replace('/', ' ') })
                val p = Names.path("", name)
                val body = c.vault.withTag(t).filter { it != p }.sortedBy { Md.baseName(it).lowercase() }.joinToString("\n") { linkLine(c.vault, it) }
                Out.Put(write = listOf(p to managed(c.vault.text(p), name, "moc", body)), open = p, msg = "@m_created|$name")
            }
        }
        note(l, "insert_index", "folder_notes", { listOf(Param("scope"), Param("style", "list", listOf("list", "embed", "table"))) }) { c, a ->
            val ps = Query.scope(c.vault, arg(a, "scope")).filter { it != c.path }
            val st = arg(a, "style").ifEmpty { "list" }
            val body = when (st) {
                "embed" -> ps.joinToString("\n\n") { "![[" + AutoLink.target(c.vault, it) + "]]" }
                "table" -> "| Note | Words |\n| --- | --- |\n" + ps.joinToString("\n") { "| [[" + AutoLink.target(c.vault, it) + "]] | " + c.vault.words(it) + " |" }
                else -> ps.joinToString("\n") { linkLine(c.vault, it) }
            }
            if (ps.isEmpty()) Out.Fail("@m_no_notes") else { val e = Fmt.insert(c.text, c.s, c.e, body); Out.Edit(e.text, e.s, e.e) }
        }

        // ---- proprietăți în masă ----
        glob(l, "props_set", "bulk_props", { listOf(Param("scope"), Param("key"), Param("value")) }) { c, a ->
            val k = arg(a, "key")
            if (k.isEmpty()) Out.Fail("@m_no_key") else {
                val w = LinkedHashMap<String, String>()
                for (p in Query.scope(c.vault, arg(a, "scope"))) { val x = c.vault.text(p) ?: continue; val y = Props.set(x, k, yamlValue(arg(a, "value"))); if (x != y) w[p] = y }
                done(w, "@m_props_changed|${w.size}")
            }
        }
        glob(l, "props_remove", "bulk_props", { listOf(Param("scope"), Param("key")) }) { c, a ->
            val k = arg(a, "key")
            if (k.isEmpty()) Out.Fail("@m_no_key") else {
                val w = LinkedHashMap<String, String>()
                for (p in Query.scope(c.vault, arg(a, "scope"))) { val x = c.vault.text(p) ?: continue; val y = Props.remove(x, k); if (x != y) w[p] = y }
                done(w, "@m_props_changed|${w.size}")
            }
        }
        glob(l, "props_rename", "bulk_props", { listOf(Param("scope"), Param("old"), Param("new")) }) { c, a ->
            if (arg(a, "old").isEmpty() || arg(a, "new").isEmpty()) Out.Fail("@m_no_key") else {
                val w = LinkedHashMap<String, String>()
                for (p in Query.scope(c.vault, arg(a, "scope"))) { val x = c.vault.text(p) ?: continue; val y = Props.rename(x, arg(a, "old"), arg(a, "new")); if (x != y) w[p] = y }
                done(w, "@m_props_changed|${w.size}")
            }
        }
        glob(l, "props_add_item", "bulk_props", { listOf(Param("scope"), Param("key", "aliases"), Param("item")) }) { c, a ->
            if (arg(a, "key").isEmpty() || arg(a, "item").isEmpty()) Out.Fail("@m_no_key") else {
                val w = LinkedHashMap<String, String>()
                for (p in Query.scope(c.vault, arg(a, "scope"))) { val x = c.vault.text(p) ?: continue; val y = Props.addItem(x, arg(a, "key"), arg(a, "item")); if (x != y) w[p] = y }
                done(w, "@m_props_changed|${w.size}")
            }
        }
        glob(l, "props_remove_item", "bulk_props", { listOf(Param("scope"), Param("key", "aliases"), Param("item")) }) { c, a ->
            if (arg(a, "key").isEmpty() || arg(a, "item").isEmpty()) Out.Fail("@m_no_key") else {
                val w = LinkedHashMap<String, String>()
                for (p in Query.scope(c.vault, arg(a, "scope"))) { val x = c.vault.text(p) ?: continue; val y = Props.removeItem(x, arg(a, "key"), arg(a, "item")); if (x != y) w[p] = y }
                done(w, "@m_props_changed|${w.size}")
            }
        }
        note(l, "alias_add", "bulk_props", { listOf(Param("alias")) }) { c, a ->
            if (arg(a, "alias").isEmpty()) Out.Fail("@m_no_key") else edited(c, Props.addItem(c.text, "aliases", arg(a, "alias")))
        }
        glob(l, "aliases_from_h1", "bulk_props", { listOf(Param("scope")) }) { c, a ->
            val w = LinkedHashMap<String, String>()
            for (p in Query.scope(c.vault, arg(a, "scope"))) {
                val x = c.vault.text(p) ?: continue
                val h1 = c.vault.info(p)?.headings?.firstOrNull { it.level == 1 }?.text ?: continue
                if (h1.equals(Md.baseName(p), true)) continue
                val y = Props.addItem(x, "aliases", h1); if (x != y) w[p] = y
            }
            done(w, "@m_props_changed|${w.size}")
        }

        // ---- vedere de proprietăți ----
        glob(l, "props_report", "props_view", noParams) { c, _ ->
            val keys = LinkedHashMap<String, MutableList<String>>()
            val counts = LinkedHashMap<String, Int>()
            val kinds = LinkedHashMap<String, String>()
            for (p in c.vault.paths) for ((k, v) in c.vault.info(p)?.props.orEmpty()) {
                counts[k] = (counts[k] ?: 0) + 1
                kinds.putIfAbsent(k, when (v) { is List<*> -> "list"; is Boolean -> "checkbox"; is Number -> "number"; else -> if (Regex("""^\d{4}-\d{2}-\d{2}""").containsMatchIn(v.toString())) "date" else "text" })
                val l2 = keys.getOrPut(k) { ArrayList() }
                for (s in propStrings(v)) if (l2.size < 3 && s !in l2) l2.add(s)
            }
            val items = counts.entries.sortedWith(compareBy({ -it.value }, { it.key })).map { (k, n) ->
                RItem("$k ($n)", sub = kinds[k] + " · " + keys[k].orEmpty().joinToString(", "), act = Act("props_values", mapOf("key" to k)))
            }
            Out.Show(Report("@c_props_report", listOf(if (items.isEmpty()) RB.H("@t_nothing_here") else RB.L(items))))
        }
        glob(l, "props_values", "props_view", { listOf(Param("key")) }) { c, a ->
            val k = arg(a, "key")
            val counts = sortedMapOf<String, Int>()
            for (p in c.vault.paths) for (s in propStrings(c.vault.info(p)?.props?.get(k))) counts[s] = (counts[s] ?: 0) + 1
            val items = counts.entries.sortedWith(compareBy({ -it.value }, { it.key })).map { (v, n) -> RItem(v, sub = n.toString(), act = Act("act_props_notes", mapOf("key" to k, "value" to v))) }
            Out.Show(Report("@c_props_values", listOf(RB.H(k), if (items.isEmpty()) RB.H("@t_nothing_here") else RB.L(items))))
        }
        glob(l, "act_props_notes", "props_view", { listOf(Param("key"), Param("value")) }) { c, a ->
            val k = arg(a, "key"); val v = arg(a, "value")
            val ps = c.vault.paths.filter { p -> propStrings(c.vault.info(p)?.props?.get(k)).any { it.equals(v, true) } }
            Out.Show(Report("@c_props_values", listOf(RB.H("$k = $v"), RB.L(ps.map { RItem(Md.baseName(it), path = it, sub = Names.folder(it)) }))))
        }

        // ---- redenumiri în masă ----
        glob(l, "rename_replace", "bulk_rename", { listOf(Param("scope"), Param("find"), Param("replace")) }) { c, a ->
            val f = arg(a, "find")
            if (f.isEmpty()) Out.Fail("@m_no_find") else renamed(renames(c, Query.scope(c.vault, arg(a, "scope"))) { n, _ -> if (n.contains(f, true)) n.replace(f, a["replace"] ?: "", true) else null })
        }
        glob(l, "rename_affix", "bulk_rename", { listOf(Param("scope"), Param("prefix"), Param("suffix")) }) { c, a ->
            val pre = a["prefix"] ?: ""; val suf = a["suffix"] ?: ""
            if (pre.isEmpty() && suf.isEmpty()) Out.Fail("@m_no_find") else renamed(renames(c, Query.scope(c.vault, arg(a, "scope"))) { n, _ -> pre + n + suf })
        }
        glob(l, "rename_case", "bulk_rename", { listOf(Param("scope"), Param("mode", "lower", listOf("lower", "upper", "title", "slug"))) }) { c, a ->
            val m = arg(a, "mode")
            renamed(renames(c, Query.scope(c.vault, arg(a, "scope"))) { n, _ ->
                when (m) {
                    "upper" -> n.uppercase()
                    "title" -> titleCase(n)
                    "slug" -> n.lowercase().replace(Regex("""[^\p{L}\p{N}_\-]+"""), "-").trim('-')
                    else -> n.lowercase()
                }
            })
        }
        glob(l, "rename_from_prop", "bulk_rename", { listOf(Param("scope"), Param("key", "title")) }) { c, a ->
            val k = arg(a, "key")
            if (k.isEmpty()) Out.Fail("@m_no_key") else renamed(renames(c, Query.scope(c.vault, arg(a, "scope"))) { _, p -> propStrings(c.vault.info(p)?.props?.get(k)).firstOrNull()?.takeIf { it.isNotBlank() } })
        }

        // ---- titluri: redenumire cu legături, sincronizare nume ↔ titlu ----
        note(l, "heading_rename", "headings_sync", { c ->
            val i = Sections.at(c.text, Sections.lineOf(c.text, c.s))
            listOf(Param("to", if (i == null) "" else Md.parse(c.text).headings[i].text))
        }) { c, a ->
            val i = Sections.at(c.text, Sections.lineOf(c.text, c.s))
            val to = arg(a, "to")
            if (i == null) Out.Fail("@m_no_heading") else if (to.isEmpty()) Out.Fail("@m_no_title") else {
                val h = Md.parse(c.text).headings[i]
                val lines = c.text.split("\n").toMutableList()
                lines[h.line] = "#".repeat(h.level) + " " + to
                val me = c.path!!
                val w = LinkedHashMap<String, String>()
                w[me] = Links.renameHeading(c.vault, lines.joinToString("\n"), me, me, h.text, to)
                for (p in c.vault.paths) { if (p == me) continue; val t = c.vault.text(p) ?: continue; val n = Links.renameHeading(c.vault, t, p, me, h.text, to); if (n != t) w[p] = n }
                Out.Put(write = w.toList(), msg = "@m_headings_changed|${w.size - 1}")
            }
        }
        note(l, "sync_name_to_h1", "headings_sync", noParams) { c, _ ->
            val h1 = Md.parse(c.text).headings.firstOrNull { it.level == 1 }?.text
            val nn = if (h1 == null) "" else Names.file(h1)
            if (h1 == null) Out.Fail("@m_no_heading")
            else if (nn == title(c)) Out.Msg("@m_nothing_changed")
            else {
                val np = Names.path(Names.folder(c.path ?: ""), nn)
                if (c.vault.paths.any { it.lowercase() == np.lowercase() }) Out.Fail("@m_exists") else Out.Put(rename = listOf(c.path!! to np), open = np, msg = "@m_moved|$np")
            }
        }
        note(l, "sync_h1_to_name", "headings_sync", noParams) { c, _ ->
            val lines = c.text.split("\n").toMutableList()
            val h1 = Md.parse(c.text).headings.firstOrNull { it.level == 1 }
            if (h1 != null) lines[h1.line] = "# " + title(c) else lines.add(Md.frontmatter(c.text).second, "# " + title(c))
            edited(c, lines.joinToString("\n"))
        }

        // ---- legături automate ----
        note(l, "link_mentions", "auto_link", { listOf(Param("which", "first", listOf("first", "all"))) }) { c, a ->
            val names = AutoLink.names(c.vault, listOf(c.path!!))
            val first = arg(a, "which") != "all"
            val w = LinkedHashMap<String, String>()
            for (p in c.vault.paths) { if (p == c.path) continue; val t = c.vault.text(p) ?: continue; val n = AutoLink.link(t, names, first); if (n != t) w[p] = n }
            done(w, "@m_linked|${w.size}")
        }
        note(l, "autolink", "auto_link", { listOf(Param("which", "first", listOf("first", "all"))) }) { c, a ->
            val names = AutoLink.names(c.vault, c.vault.paths.filter { it != c.path })
            val first = arg(a, "which") != "all"
            if (c.s == c.e) edited(c, AutoLink.link(c.text, names, first))
            else {
                val r = AutoLink.link(c.text.substring(c.s, c.e), names, first, skipFront = false)
                if (r == c.text.substring(c.s, c.e)) Out.Msg("@m_nothing_changed") else Out.Edit(c.text.substring(0, c.s) + r + c.text.substring(c.e), c.s, c.s + r.length)
            }
        }
    }
}
