package tf.trom.mindstorm.core.vault

/** Un nod al hărții minții. */
class MNode(val text: String, val children: MutableList<MNode> = ArrayList())

/** Harta minții dintr-o notă: titlurile și elementele de listă devin ramuri. */
object MindMap {
    private val head = Regex("""^(#{1,6})\s+(.*?)\s*#*\s*$""")
    private val item = Regex("""^(\s*)(?:[-*+]|\d+[.)])\s+(.*)$""")
    private val link = Regex("""\[\[([^\]|]*)(?:\|([^\]]*))?]]""")

    private fun clean(s: String): String = link.replace(s) { m -> m.groupValues[2].ifEmpty { m.groupValues[1].substringAfterLast('/') } }
        .replace(Regex("""\s\^[A-Za-z0-9\-]+\s*$"""), "").replace("**", "").replace("==", "").trim()

    fun tree(text: String, title: String): MNode {
        val root = MNode(title)
        val stack = ArrayList<Pair<Int, MNode>>()
        stack.add(0 to root)
        var fence = false
        val fm = Md.frontmatter(text).second
        for ((n, raw) in text.split("\n").withIndex()) {
            if (n < fm) continue
            val t = raw.trimStart()
            if (t.startsWith("```") || t.startsWith("~~~")) { fence = !fence; continue }
            if (fence) continue
            val h = head.find(raw)
            val li = item.find(raw)
            val lvl: Int
            val txt: String
            if (h != null) { lvl = h.groupValues[1].length; txt = clean(h.groupValues[2]) }
            else if (li != null) { lvl = 7 + li.groupValues[1].replace("\t", "    ").length; txt = clean(li.groupValues[2]) }
            else continue
            if (txt.isEmpty()) continue
            if (lvl == 1 && txt == title && root.children.isEmpty()) continue
            while (stack.size > 1 && stack.last().first >= lvl) stack.removeAt(stack.size - 1)
            val node = MNode(txt)
            stack.last().second.children.add(node)
            stack.add(lvl to node)
        }
        return root
    }

    fun render(root: MNode): String {
        val sb = StringBuilder(root.text)
        fun go(n: MNode, prefix: String) {
            for ((i, c) in n.children.withIndex()) {
                val last = i == n.children.size - 1
                sb.append('\n').append(prefix).append(if (last) "└─ " else "├─ ").append(c.text)
                go(c, prefix + if (last) "   " else "│  ")
            }
        }
        go(root, "")
        return sb.toString()
    }

    /** Canvas (JSON Canvas): rădăcina în stânga, câte o coloană pe nivel, frunzele pe rânduri. */
    fun canvas(root: MNode): Canvas {
        val nodes = ArrayList<CNode>()
        val edges = ArrayList<CEdge>()
        var row = 0
        var id = 0
        fun go(n: MNode, depth: Int): Pair<String, Double> {
            val me = "n" + id++
            val ys = ArrayList<Double>()
            val kids = n.children.map { go(it, depth + 1) }
            val y = if (kids.isEmpty()) (row++).toDouble() else (kids.first().second + kids.last().second) / 2
            nodes.add(CNode(me, "text", depth * 320, (y * 90).toInt(), 260, 60, text = n.text))
            for ((cid, _) in kids) edges.add(CEdge("e$cid", me, cid))
            ys.clear()
            return me to y
        }
        go(root, 0)
        return Canvas(nodes.sortedBy { it.id.removePrefix("n").toInt() }, edges)
    }
}

/** Blocuri, captură rapidă, semne de carte, căutări salvate, harta minții. */
object CmdNav {
    private val noParams: (Ctx) -> List<Param> = { emptyList() }
    private val YESNO = listOf("no", "yes")
    private fun note(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, true, params, run)) }
    private fun glob(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, false, params, run)) }
    private fun arg(a: Map<String, String>, k: String): String = (a[k] ?: "").trim()

    private const val BOOKMARKS = "Bookmarks.md"
    private const val SEARCHES = "Searches.md"
    private val searchLine = Regex("""^\s*[-*+]\s+(.+?)\s+::\s+(.+)$""")

    /** Numele după care se leagă o notă: scurt dacă e unic, altfel calea fără .md. */
    private fun linkName(v: Vault, path: String): String = Md.baseName(path).let { if (it in v.linkNames(path)) it else path.removeSuffix(".md") }

    private fun appendLine(old: String?, header: String, line: String): String {
        val base = (old ?: header).trimEnd('\n')
        return base + "\n" + line + "\n"
    }

    private fun savedSearches(v: Vault): List<Pair<String, String>> =
        (v.text(SEARCHES) ?: "").split("\n").mapNotNull { searchLine.find(it)?.let { m -> m.groupValues[1] to m.groupValues[2].trim() } }

    private fun hits(v: Vault, query: String, title: String): Report {
        val h = v.search(query)
        return Report(title, if (h.isEmpty()) listOf(RB.H("@m_no_notes")) else listOf(RB.H("@t_search_hits|${h.size}"), RB.L(h.map { RItem(it.path.removeSuffix(".md"), it.path, it.snippet) })))
    }

    fun add(l: MutableList<Cmd>) {
        // ---- blocuri ----
        note(l, "block_id", "block_id", noParams) { c, _ ->
            val ln = Blocks.targetLine(c.text, c.s) ?: return@note Out.Fail("@m_block_none")
            val lines = c.text.split("\n").toMutableList()
            val existing = Blocks.idOf(lines[ln])
            if (existing != null) return@note Out.Clip("[[" + linkName(c.vault, c.path!!) + "#^" + existing + "]]", "@m_block_copied")
            val id = Blocks.newId(c.path + "\n" + lines[ln], Blocks.all(c.vault) + c.text.split("\n").mapNotNull { Blocks.idOf(it) })
            val at = lines.take(ln).sumOf { it.length + 1 } + lines[ln].trimEnd().length
            val t = c.text.substring(0, at) + " ^" + id + c.text.substring(at)
            val sh = if (at <= c.s) id.length + 2 else 0
            Out.Edit(t, c.s + sh, c.e + sh)
        }

        note(l, "block_link", "block_link", { listOf(Param("find"), Param("style", "link", listOf("link", "ref"))) }) { c, a ->
            val q = arg(a, "find")
            if (q.isEmpty()) return@note Out.Fail("@m_no_find")
            val (p, id, _) = Blocks.search(c.vault, q, 1).firstOrNull() ?: return@note Out.Fail("@m_no_notes")
            val ins = if (arg(a, "style") == "ref") "(($id))" else "[[" + linkName(c.vault, p) + "#^" + id + "]]"
            Out.Edit(c.text.substring(0, c.s) + ins + c.text.substring(c.e), c.s + ins.length, c.s + ins.length)
        }

        glob(l, "block_check", "block_check", noParams) { c, _ -> Out.Show(Blocks.check(c.vault)) }

        // ---- captură rapidă ----
        glob(l, "capture", "capture", { listOf(Param("thought"), Param("to", "inbox", listOf("inbox", "daily")), Param("task", "no", YESNO)) }) { c, a ->
            val txt = arg(a, "thought").replace("\n", " ")
            if (txt.isEmpty()) return@glob Out.Fail("@m_no_find")
            val line = "- " + (if (arg(a, "task") == "yes") "[ ] " else "") + c.time + " " + txt
            val (p, t) = if (arg(a, "to") == "daily") {
                val (dp, nt) = Periodic.ensure(c.vault, PKind.DAY, c.today, c.time, c.lang)
                dp to appendLine(nt ?: c.vault.text(dp), "", line)
            } else "Inbox.md" to appendLine(c.vault.text("Inbox.md"), "# Inbox\n", line)
            Out.Put(write = listOf(p to t), msg = "@m_captured|${p.removeSuffix(".md")}")
        }

        // ---- semne de carte ----
        note(l, "bookmark_add", "bookmarks", noParams) { c, _ ->
            val name = linkName(c.vault, c.path!!)
            val old = c.vault.text(BOOKMARKS)
            if (old != null && old.split("\n").any { it.trim() == "- [[$name]]" }) return@note Out.Fail("@m_nothing_changed")
            Out.Put(write = listOf(BOOKMARKS to appendLine(old, "# Bookmarks\n", "- [[$name]]")), msg = "@m_bookmarked")
        }
        note(l, "bookmark_remove", "bookmarks", noParams) { c, _ ->
            val old = c.vault.text(BOOKMARKS) ?: return@note Out.Fail("@m_nothing_changed")
            val name = linkName(c.vault, c.path!!)
            val kept = old.split("\n").filter { it.trim() != "- [[$name]]" }
            if (kept.size == old.split("\n").size) Out.Fail("@m_nothing_changed") else Out.Put(write = listOf(BOOKMARKS to kept.joinToString("\n")), msg = "@m_bookmark_removed")
        }
        glob(l, "bookmarks", "bookmarks", noParams) { c, _ ->
            val items = (c.vault.text(BOOKMARKS) ?: "").split("\n").mapNotNull { Regex("""^\s*[-*+]\s+\[\[([^\]|#]+)""").find(it)?.groupValues?.get(1)?.trim() }
                .map { n -> val p = c.vault.resolve(n); RItem(n, p, if (p == null) "@t_missing" else "") }
            Out.Show(Report("@c_bookmarks", if (items.isEmpty()) listOf(RB.H("@t_bookmarks_none")) else listOf(RB.L(items))))
        }

        // ---- căutări salvate ----
        glob(l, "search_save", "searches", { listOf(Param("name"), Param("terms")) }) { c, a ->
            val name = arg(a, "name")
            val q = arg(a, "terms")
            if (name.isEmpty() || q.isEmpty()) return@glob Out.Fail("@m_no_find")
            val line = "- $name :: $q"
            val old = c.vault.text(SEARCHES)
            val lines = (old ?: "# Searches\n").trimEnd('\n').split("\n")
            val i = lines.indexOfFirst { searchLine.find(it)?.groupValues?.get(1) == name }
            val out = if (i >= 0) lines.toMutableList().also { it[i] = line }.joinToString("\n") + "\n" else lines.joinToString("\n") + "\n" + line + "\n"
            Out.Put(write = listOf(SEARCHES to out), msg = "@m_search_saved|$name")
        }
        glob(l, "searches", "searches", noParams) { c, _ ->
            val s = savedSearches(c.vault)
            Out.Show(Report("@c_searches", if (s.isEmpty()) listOf(RB.H("@t_searches_none")) else listOf(RB.L(s.map { (n, q) -> RItem(n, null, q, Act("act_search_run", mapOf("terms" to q))) }))))
        }
        glob(l, "search_run", "searches", { c -> listOf(Param("terms"), Param("name", "", listOf("") + savedSearches(c.vault).map { it.first })) }) { c, a ->
            val q = arg(a, "terms").ifEmpty { savedSearches(c.vault).firstOrNull { it.first == arg(a, "name") }?.second ?: "" }
            if (q.isEmpty()) Out.Fail("@m_no_find") else Out.Show(hits(c.vault, q, "@c_search_run"))
        }
        glob(l, "search_delete", "searches", { c -> listOf(Param("name", "", savedSearches(c.vault).map { it.first })) }) { c, a ->
            val lines = (c.vault.text(SEARCHES) ?: "").split("\n")
            val kept = lines.filter { searchLine.find(it)?.groupValues?.get(1) != arg(a, "name") }
            if (kept.size == lines.size) Out.Fail("@m_nothing_changed") else Out.Put(write = listOf(SEARCHES to kept.joinToString("\n")), msg = "@m_search_deleted")
        }
        l.add(Cmd("act_search_run", "searches", false, noParams) { c, a -> Out.Show(hits(c.vault, arg(a, "terms"), "@c_search_run")) })

        // ---- harta minții ----
        note(l, "mindmap", "mindmap", noParams) { c, _ ->
            val t = MindMap.tree(c.text, Md.titleOf(c.path!!, c.text))
            Out.Show(Report("@c_mindmap", if (t.children.isEmpty()) listOf(RB.H("@t_nothing_here")) else listOf(RB.Mono(MindMap.render(t)))))
        }
        note(l, "mindmap_canvas", "mindmap", noParams) { c, _ ->
            val t = MindMap.tree(c.text, Md.titleOf(c.path!!, c.text))
            if (t.children.isEmpty()) Out.Fail("@m_nothing_changed")
            else Out.Share(Md.baseName(c.path) + ".canvas", CanvasIo.write(MindMap.canvas(t)).toByteArray(Charsets.UTF_8), "application/json")
        }
    }
}
