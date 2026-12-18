package tf.trom.mindstorm.core.vault

/** Comenzile de analiză: sănătatea vault-ului, graf, note similare, statistici, obiective de scris. */
object CmdAnalysis {
    private val noParams: (Ctx) -> List<Param> = { emptyList() }
    private val YESNO = listOf("no", "yes")

    private fun note(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, true, params, run)) }
    private fun glob(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, false, params, run)) }

    private fun arg(a: Map<String, String>, k: String): String = (a[k] ?: "").trim()
    private fun int(a: Map<String, String>, k: String, d: Int): Int = arg(a, k).toIntOrNull() ?: d

    private fun item(v: Vault, p: String, sub: String = ""): RItem = RItem(Md.baseName(p), path = p, sub = sub)
    private fun pct(x: Double): String = "" + Math.round(x * 100) + "%"

    private fun rows(text: String, lang: String): List<RItem> {
        val s = TextStats.of(text, lang)
        val l = ArrayList<RItem>()
        fun add(k: String, v: Any) { l.add(RItem("@t_s_$k", sub = v.toString())) }
        add("words", s.words); add("chars", s.chars); add("chars_nospace", s.charsNoSpace)
        add("sentences", s.sentences); add("paragraphs", s.paragraphs); add("lines", s.lines)
        add("unique", s.unique.toString() + " (" + TextStats.pct(s.unique, s.words) + "%)")
        l.add(RItem("@t_s_read_time", sub = "@t_min|" + TextStats.reading(s.words)))
        l.add(RItem("@t_s_speak_time", sub = "@t_min|" + TextStats.speaking(s.words)))
        if (s.sentences > 0) { add("avg_sentence", TextStats.f1(s.words.toDouble() / s.sentences)); add("longest_sentence", s.longest) }
        TextStats.flesch(s)?.let { add("flesch", TextStats.f1(it)) }
        TextStats.grade(s)?.let { add("grade", TextStats.f1(it)) }
        return l
    }

    fun add(l: MutableList<Cmd>) {
        // ---- sănătatea vault-ului ----
        glob(l, "health_report", "health", noParams) { c, _ -> Out.Show(Health.report(c.vault)) }
        glob(l, "act_create_note", "health", { listOf(Param("name")) }) { c, a ->
            val n = arg(a, "name").trim('/')
            if (n.isEmpty() || n.contains("..")) Out.Fail("@m_no_title") else {
                val p = Names.path("", n)
                if (c.vault.text(p) != null) Out.Msg("@m_exists")
                else Out.Put(write = listOf(p to "# " + Md.baseName(p) + "\n"), msg = "@m_created|" + Md.baseName(p), then = Act("health_report"))
            }
        }
        glob(l, "create_missing", "health", { listOf(Param("folder")) }) { c, a ->
            val w = ArrayList<Pair<String, String>>()
            for (t in c.vault.unresolved().keys) {
                if (t.contains("..") || t.trim('/').isEmpty()) continue
                val p = Names.path(arg(a, "folder"), t.trim('/'))
                if (c.vault.text(p) == null && w.none { it.first == p }) w.add(p to "# " + Md.baseName(p) + "\n")
            }
            if (w.isEmpty()) Out.Msg("@m_nothing_changed") else Out.Put(write = w, msg = "@m_created_n|${w.size}")
        }
        glob(l, "delete_empty", "health", { listOf(Param("confirm", "no", YESNO)) }) { c, a ->
            if (arg(a, "confirm") != "yes") Out.Fail("@m_confirm") else {
                val del = c.vault.paths.filter { p -> Goals.words(c.vault.text(p) ?: "") == 0 && c.vault.backlinks(p).isEmpty() }
                if (del.isEmpty()) Out.Msg("@m_nothing_changed") else Out.Put(delete = del, msg = "@m_deleted_n|${del.size}")
            }
        }

        // ---- graf ----
        glob(l, "graph_report", "graph_stats", noParams) { c, _ ->
            val g = GraphX(c.vault)
            if (g.n == 0) Out.Show(Report("@c_graph_report", listOf(RB.H("@t_nothing_here")))) else {
                val comps = g.components()
                val isolated = (0 until g.n).count { g.adj[it].isEmpty() }
                val avg = 2.0 * g.edges / g.n
                val dens = if (g.n < 2) 0.0 else g.edges.toDouble() / (g.n.toDouble() * (g.n - 1))
                val rank = g.pageRank()
                fun top(f: (Int) -> Double): List<RItem> = (0 until g.n).sortedWith(compareBy({ -f(it) }, { g.nodes[it] })).take(10).filter { f(it) > 0 }
                    .map { RItem(Md.baseName(g.nodes[it]), path = g.nodes[it], sub = TextStats.f1(f(it))) }
                Out.Show(Report("@c_graph_report", listOf(
                    RB.L(listOf(
                        RItem("@t_g_notes", sub = "${g.n}"), RItem("@t_g_links", sub = "${g.edges}"), RItem("@t_g_components", sub = "${comps.size}"),
                        RItem("@t_g_largest", sub = "${comps[0].size}"), RItem("@t_g_isolated", sub = "$isolated"),
                        RItem("@t_g_avg_degree", sub = TextStats.f1(avg)), RItem("@t_g_density", sub = "" + (Math.round(dens * 10000) / 100.0) + "%"),
                    )),
                    RB.H("@t_g_top_in"), RB.L(top { g.inn[it].size.toDouble() }),
                    RB.H("@t_g_top_out"), RB.L(top { g.out[it].size.toDouble() }),
                    RB.H("@t_g_top_rank"), RB.L(top { rank[it] * 1000 }),
                )))
            }
        }
        glob(l, "graph_hubs", "graph_stats", { listOf(Param("top", "25")) }) { c, a ->
            val g = GraphX(c.vault)
            val rank = g.pageRank(); val bc = g.betweenness()
            val order = (0 until g.n).sortedWith(compareBy({ -rank[it] }, { g.nodes[it] })).take(int(a, "top", 25))
            Out.Show(Report("@c_graph_hubs", listOf(RB.T(
                listOf("@t_col_note", "@t_col_in", "@t_col_out", "@t_col_rank", "@t_col_between"),
                order.map { listOf(Md.baseName(g.nodes[it]), g.inn[it].size.toString(), g.out[it].size.toString(), TextStats.f1(rank[it] * 1000), TextStats.f1(bc[it])) },
                order.map { g.nodes[it] },
            ))))
        }
        glob(l, "graph_components", "graph_stats", noParams) { c, _ ->
            val g = GraphX(c.vault)
            val blocks = ArrayList<RB>()
            val comps = g.components()
            val lone = comps.filter { it.size == 1 }
            for ((k, comp) in comps.filter { it.size > 1 }.withIndex()) {
                blocks.add(RB.H("@t_g_comp|${k + 1}|${comp.size}"))
                blocks.add(RB.L(comp.sortedWith(compareBy({ -g.adj[it].size }, { g.nodes[it] })).take(40).map { item(c.vault, g.nodes[it], "${g.adj[it].size}") }))
            }
            if (lone.isNotEmpty()) { blocks.add(RB.H("@t_g_isolated_n|${lone.size}")); blocks.add(RB.L(lone.take(60).map { item(c.vault, g.nodes[it[0]]) })) }
            if (blocks.isEmpty()) blocks.add(RB.H("@t_nothing_here"))
            Out.Show(Report("@c_graph_components", blocks))
        }
        glob(l, "graph_path", "graph_stats", { listOf(Param("from"), Param("to")) }) { c, a ->
            val pa = c.vault.resolve(arg(a, "from"), c.path); val pb = c.vault.resolve(arg(a, "to"), c.path)
            if (arg(a, "from").isEmpty() || arg(a, "to").isEmpty() || pa == null || pb == null) Out.Fail("@m_no_target") else {
                val g = GraphX(c.vault)
                val r = g.path(g.index(pa)!!, g.index(pb)!!)
                if (r == null) Out.Msg("@m_no_path") else Out.Show(Report("@c_graph_path", listOf(RB.H("@t_g_steps|${r.size - 1}"), RB.L(r.mapIndexed { i, k -> item(c.vault, g.nodes[k], "${i}") }))))
            }
        }
        note(l, "graph_related", "graph_stats", { listOf(Param("top", "20")) }) { c, a ->
            val g = GraphX(c.vault)
            val i = g.index(c.path!!)
            if (i == null) Out.Fail("@m_no_notes") else {
                val s = g.suggest(i, int(a, "top", 20))
                Out.Show(Report("@c_graph_related", listOf(if (s.isEmpty()) RB.H("@t_nothing_here") else RB.T(
                    listOf("@t_col_note", "@t_col_common", "@t_col_jaccard", "@t_col_adamic"),
                    s.map { listOf(Md.baseName(g.nodes[it.to]), it.common.toString(), pct(it.jaccard), TextStats.f1(it.aa)) },
                    s.map { g.nodes[it.to] },
                ))))
            }
        }
        glob(l, "graph_communities", "graph_stats", noParams) { c, _ ->
            val g = GraphX(c.vault)
            val lab = g.communities()
            val groups = (0 until g.n).groupBy { lab[it] }.values.filter { it.size > 1 }.sortedWith(compareBy({ -it.size }, { it[0] }))
            val blocks = ArrayList<RB>()
            for ((k, grp) in groups.withIndex()) {
                blocks.add(RB.H("@t_g_comm|${k + 1}|${grp.size}"))
                blocks.add(RB.L(grp.sortedWith(compareBy({ -g.adj[it].size }, { g.nodes[it] })).take(8).map { item(c.vault, g.nodes[it], "${g.adj[it].size}") }))
            }
            if (blocks.isEmpty()) blocks.add(RB.H("@t_nothing_here"))
            Out.Show(Report("@c_graph_communities", blocks))
        }
        note(l, "graph_distance", "graph_stats", { listOf(Param("depth", "3")) }) { c, a ->
            val g = GraphX(c.vault)
            val i = g.index(c.path!!)
            if (i == null) Out.Fail("@m_no_notes") else {
                val depth = int(a, "depth", 3).coerceIn(1, 8)
                val d = g.bfs(i, depth)
                val blocks = ArrayList<RB>()
                for (k in 1..depth) {
                    val at = (0 until g.n).filter { d[it] == k }.sortedBy { g.nodes[it] }
                    if (at.isEmpty()) continue
                    blocks.add(RB.H("@t_g_dist|$k|${at.size}"))
                    blocks.add(RB.L(at.take(40).map { item(c.vault, g.nodes[it]) }))
                }
                if (blocks.isEmpty()) blocks.add(RB.H("@t_nothing_here"))
                Out.Show(Report("@c_graph_distance", blocks))
            }
        }

        // ---- note similare ----
        note(l, "similar_notes", "similar", { listOf(Param("top", "15")) }) { c, a ->
            val s = Similar(c.vault).similar(c.path!!, int(a, "top", 15))
            Out.Show(Report("@c_similar_notes", listOf(if (s.isEmpty()) RB.H("@t_nothing_here") else RB.L(s.map { item(c.vault, it.first, pct(it.second)) }))))
        }
        note(l, "similar_links", "similar", { listOf(Param("top", "15")) }) { c, a ->
            val linked = HashSet<String>()
            for (b in c.vault.backlinks(c.path!!)) linked.add(b.from)
            for (o in c.vault.outgoing(c.path)) c.vault.resolve(o.target, c.path)?.let { linked.add(it) }
            val s = Similar(c.vault).similar(c.path, 100).filter { it.first !in linked }.take(int(a, "top", 15))
            Out.Show(Report("@c_similar_links", listOf(if (s.isEmpty()) RB.H("@t_nothing_here") else RB.L(s.map { item(c.vault, it.first, pct(it.second)) }))))
        }
        note(l, "keywords", "similar", { listOf(Param("top", "10")) }) { c, a ->
            val k = Similar(c.vault).keywords(c.path!!, int(a, "top", 10))
            Out.Show(Report("@c_keywords", listOf(if (k.isEmpty()) RB.H("@t_nothing_here") else RB.L(k.map { RItem(it.first, sub = TextStats.f1(it.second), act = Act("tag_add_note", mapOf("tag" to it.first))) }))))
        }
        note(l, "tag_suggest", "similar", noParams) { c, _ ->
            val sim = Similar(c.vault)
            val have = c.vault.info(c.path!!)?.tags.orEmpty().map { it.lowercase() }.toSet()
            val score = HashMap<String, Double>()
            for ((p, s) in sim.similar(c.path, 8)) for (t in c.vault.info(p)?.tags.orEmpty()) if (t.lowercase() !in have) score[t] = (score[t] ?: 0.0) + s
            val top = score.entries.sortedWith(compareBy({ -it.value }, { it.key })).take(10)
            Out.Show(Report("@c_tag_suggest", listOf(if (top.isEmpty()) RB.H("@t_nothing_here") else RB.L(top.map { RItem("#" + it.key, sub = TextStats.f1(it.value), act = Act("tag_add_note", mapOf("tag" to it.key))) }))))
        }
        glob(l, "duplicates_similar", "similar", { listOf(Param("threshold", "0.85")) }) { c, a ->
            val th = (arg(a, "threshold").toDoubleOrNull() ?: 0.85).coerceIn(0.1, 1.0)
            val ps = Similar(c.vault).pairs(th)
            Out.Show(Report("@c_duplicates_similar", listOf(if (ps.isEmpty()) RB.H("@t_nothing_here") else RB.L(ps.take(60).map { RItem(Md.baseName(it.first) + " ≈ " + Md.baseName(it.second), path = it.first, sub = pct(it.third)) }))))
        }
        note(l, "related_insert", "similar", { listOf(Param("count", "5"), Param("heading", "Related")) }) { c, a ->
            val s = Similar(c.vault).similar(c.path!!, int(a, "count", 5))
            if (s.isEmpty()) Out.Fail("@m_no_notes") else {
                val body = "## " + arg(a, "heading").ifEmpty { "Related" } + "\n\n" + s.joinToString("\n") { "- [[" + AutoLink.target(c.vault, it.first) + "]]" } + "\n"
                val nt = c.text.trimEnd() + "\n\n" + body
                Out.Edit(nt, nt.length, nt.length)
            }
        }

        // ---- statistici ----
        glob(l, "vault_stats", "stats", noParams) { c, _ -> Out.Show(VaultStats.report(c.vault)) }
        note(l, "note_stats", "stats", noParams) { c, _ ->
            val body = Md.body(c.text)
            val blocks = ArrayList<RB>()
            val info = c.vault.info(c.path!!)
            val mine = rows(body, c.lang).toMutableList()
            if (info != null) {
                mine.add(RItem("@t_s_headings", sub = "${info.headings.size}"))
                mine.add(RItem("@t_s_links_out", sub = "${info.links.size}"))
                mine.add(RItem("@t_s_backlinks", sub = "${c.vault.backlinks(c.path).size}"))
                mine.add(RItem("@t_s_tags", sub = "${info.tags.size}"))
                mine.add(RItem("@t_s_tasks_open", sub = "${info.tasks.count { !it.done }}"))
            }
            blocks.add(RB.L(mine))
            if (c.s != c.e) { blocks.add(RB.H("@t_s_selection")); blocks.add(RB.L(rows(c.text.substring(c.s, c.e), c.lang))) }
            Out.Show(Report("@c_note_stats", blocks))
        }
        glob(l, "word_freq", "stats", { listOf(Param("scope"), Param("top", "30"), Param("min", "4")) }) { c, a ->
            val ps = if (arg(a, "scope").lowercase() == "this" && c.path != null) listOf(c.path) else Query.scope(c.vault, arg(a, "scope"))
            Out.Show(VaultStats.frequency(c.vault, ps, int(a, "top", 30), int(a, "min", 4)))
        }
        note(l, "count_selection", "stats", noParams) { c, _ ->
            val t = if (c.s != c.e) c.text.substring(c.s, c.e) else Md.body(c.text)
            val s = TextStats.of(t, c.lang)
            Out.Msg("@m_counts|${s.words}|${s.chars}|${TextStats.reading(s.words)}")
        }
        glob(l, "stats_timeline", "stats", noParams) { c, _ -> Out.Show(VaultStats.timeline(c.vault)) }

        // ---- obiective de scris ----
        note(l, "goal_set", "goals", { c -> listOf(Param("words", (Goals.of(c.vault, c.path ?: "") ?: 500).toString())) }) { c, a ->
            val w = arg(a, "words").toIntOrNull()
            if (w == null || w < 0) Out.Fail("@m_bad_number") else {
                val nt = if (w == 0) Props.remove(c.text, "goal") else Props.set(c.text, "goal", w.toString())
                if (nt == c.text) Out.Msg("@m_nothing_changed") else { val d = nt.length - c.text.length; Out.Edit(nt, (c.s + d).coerceIn(0, nt.length), (c.e + d).coerceIn(0, nt.length)) }
            }
        }
        glob(l, "goals_report", "goals", noParams) { c, _ ->
            val rowsL = ArrayList<Triple<String, Int, Int>>()
            for (p in c.vault.paths) { val g = Goals.of(c.vault, p) ?: continue; rowsL.add(Triple(p, Goals.words(c.vault.text(p) ?: ""), g)) }
            if (rowsL.isEmpty()) Out.Show(Report("@c_goals_report", listOf(RB.H("@t_no_goals")))) else {
                val sorted = rowsL.sortedWith(compareBy({ -TextStats.pct(it.second, it.third) }, { it.first }))
                val tw = rowsL.sumOf { it.second }; val tg = rowsL.sumOf { it.third }
                Out.Show(Report("@c_goals_report", listOf(
                    RB.H("@t_goal_total|$tw|$tg|${TextStats.pct(tw, tg)}"),
                    RB.T(listOf("@t_col_note", "@t_col_words", "@t_col_goal", "@t_col_pct", "@t_col_bar"),
                        sorted.map { listOf(Md.baseName(it.first), it.second.toString(), it.third.toString(), TextStats.pct(it.second, it.third).toString() + "%", TextStats.bar(Math.min(it.second, it.third), it.third)) },
                        sorted.map { it.first }),
                )))
            }
        }
        note(l, "goal_progress", "goals", noParams) { c, _ ->
            val g = Goals.of(c.vault, c.path!!) ?: (Md.frontmatter(c.text).first.let { pr -> (pr["goal"] ?: pr["word-goal"])?.toString()?.trim()?.toDoubleOrNull()?.toInt() })
            if (g == null || g <= 0) Out.Fail("@m_no_goal") else {
                val w = Goals.words(c.text)
                Out.Msg("@m_goal|$w|$g|${TextStats.pct(w, g)}")
            }
        }
    }
}
