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
