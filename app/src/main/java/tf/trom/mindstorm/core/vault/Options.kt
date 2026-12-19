package tf.trom.mindstorm.core.vault

/** O funcție a modului Vault care se poate porni sau opri. `id` e și sufixul cheii de traducere `o_<id>`. */
data class Opt(val id: String, val group: String, val on: Boolean = true)

object Opts {
    val groups = listOf("edit", "tasks", "periodic", "vault", "analysis", "views", "io", "safety", "learn", "cite")

    val all: List<Opt> = listOf(
        Opt("tables", "edit"), Opt("toc", "edit"), Opt("numhead", "edit"), Opt("footnotes", "edit"),
        Opt("callouts", "edit"), Opt("format", "edit"), Opt("lists", "edit"), Opt("linter", "edit"),
        Opt("lint_save", "edit", false), Opt("smart_typo", "edit"), Opt("lines", "edit"),
        Opt("convert_links", "edit"), Opt("snippets", "edit"), Opt("dates", "edit"),
        Opt("modified", "edit", false), Opt("created", "edit", false),
        // sarcini
        Opt("task_toggle", "tasks"), Opt("task_dates", "tasks"), Opt("task_priority", "tasks"), Opt("task_recur", "tasks"),
        Opt("task_done_date", "tasks"), Opt("task_states", "tasks"), Opt("task_logseq", "tasks"), Opt("task_query", "tasks"),
        Opt("agenda", "tasks"), Opt("day_planner", "tasks"), Opt("task_archive", "tasks"), Opt("task_sort", "tasks"),
        // note periodice
        Opt("periodic", "periodic"), Opt("calendar", "periodic"), Opt("on_this_day", "periodic"), Opt("heatmap", "periodic"),
        Opt("journal_feed", "periodic"), Opt("date_links", "periodic"),
        // operații pe vault
        Opt("tag_ops", "vault"), Opt("tag_pane", "vault"), Opt("note_split", "vault"), Opt("note_extract", "vault"),
        Opt("note_merge", "vault"), Opt("note_ops", "vault"), Opt("zettel", "vault"), Opt("folder_notes", "vault"),
        Opt("bulk_props", "vault"), Opt("props_view", "vault"), Opt("bulk_rename", "vault"), Opt("headings_sync", "vault"),
        Opt("auto_link", "vault"),
        // analiză
        Opt("health", "analysis"), Opt("graph_stats", "analysis"), Opt("similar", "analysis"), Opt("stats", "analysis"), Opt("goals", "analysis"),
        // vederi
        Opt("view_table", "views"), Opt("view_list", "views"), Opt("view_board", "views"), Opt("view_calendar", "views"),
        Opt("view_gallery", "views"), Opt("view_timeline", "views"), Opt("view_chart", "views"), Opt("view_pivot", "views"),
        Opt("formulas", "views"), Opt("relations", "views"), Opt("view_saved", "views"), Opt("query", "views"),
        Opt("inline_fields", "views"), Opt("kanban_cmds", "views"), Opt("types", "views"),
        // import, reparații și export
        Opt("imp_enex", "io"), Opt("imp_opml", "io"), Opt("imp_csv", "io"), Opt("imp_html", "io"), Opt("imp_keep", "io"),
        Opt("imp_todotxt", "io"), Opt("imp_ics", "io"), Opt("imp_vcard", "io"), Opt("imp_bookmarks", "io"), Opt("imp_dayone", "io"),
        Opt("fix_notion", "io"), Opt("fix_roam", "io"), Opt("fix_logseq", "io"), Opt("fix_joplin", "io"), Opt("fix_bear", "io"),
        Opt("fix_zettlr", "io"), Opt("fix_foam", "io"),
        Opt("exp_opml", "io"), Opt("exp_html", "io"), Opt("exp_site", "io"), Opt("exp_slides", "io"), Opt("exp_docx", "io"),
        Opt("exp_epub", "io"), Opt("exp_latex", "io"), Opt("exp_csv", "io"), Opt("exp_json", "io"), Opt("exp_ics", "io"),
        Opt("exp_txt", "io"), Opt("exp_markdown", "io"), Opt("compile", "io"),
        // istoric și protecție
        Opt("hist_auto", "safety"), Opt("hist_list", "safety"), Opt("hist_snapshot", "safety"), Opt("hist_restore", "safety"),
        Opt("hist_deleted", "safety"), Opt("hist_clear", "safety"), Opt("crypt", "safety"),
        // cartonașe
        Opt("srs_new", "learn"), Opt("srs_cards", "learn"), Opt("srs_review", "learn"), Opt("srs_stats", "learn"), Opt("srs_reset", "learn"),
        // bibliografie
        Opt("bib_import", "cite"), Opt("bib_cite", "cite"), Opt("bib_list", "cite"), Opt("bib_bibliography", "cite"), Opt("bib_export", "cite"), Opt("bib_check", "cite"),
        // blocuri, captură, semne de carte, căutări, harta minții
        Opt("block_id", "vault"), Opt("block_link", "vault"), Opt("block_check", "vault"), Opt("capture", "vault"),
        Opt("bookmarks", "vault"), Opt("searches", "vault"), Opt("mindmap", "vault"),
        // înlocuire, comparare, Anki, emoji, adrese web, progres
        Opt("replace", "vault"), Opt("note_diff", "analysis"), Opt("srs_export", "learn"), Opt("emoji", "edit"),
        Opt("urls", "analysis"), Opt("task_progress", "tasks"),
    )

    val byId: Map<String, Opt> = all.associateBy { it.id }
}

/** Alegerile utilizatorului; ce nu a fost atins are valoarea implicită din [Opts]. */
class Options(initial: Map<String, Boolean> = emptyMap()) {
    private val m = HashMap<String, Boolean>(initial)

    fun on(id: String): Boolean = m[id] ?: (Opts.byId[id]?.on ?: true)
    fun set(id: String, v: Boolean) { m[id] = v }

    fun dump(): String = m.entries.sortedBy { it.key }.joinToString(",") { it.key + ":" + (if (it.value) "1" else "0") }

    companion object {
        fun load(s: String): Options {
            val o = Options()
            for (p in s.split(",")) {
                val kv = p.split(":")
                if (kv.size == 2 && kv[0].isNotBlank()) o.set(kv[0], kv[1] == "1")
            }
            return o
        }
    }
}
