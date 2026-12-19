import XCTest
@testable import MindStorm

/// Aceleași comenzi și aceleași opțiuni ca în nucleul Kotlin, în aceeași ordine (listele sunt generate din registrul Kotlin).
final class CommandListTests: XCTestCase {
    static let kotlinCommands = """
        table_new table_format table_row_add table_row_del table_row_up table_row_down table_col_add table_col_del
        table_align table_sort table_transpose table_from_csv table_to_csv toc heads_number heads_unnumber
        fn_new fn_renumber fn_inline callout callout_remove bold italic strike
        highlight code comment math underline sub sup wikilink
        mdlink clear_format list_bullet list_number list_check quote heading heading_up
        heading_down codeblock rule lint typo typo_straight lines_sort lines_unique
        lines_reverse lines_join lines_split lines_dup lines_del lines_trim lines_blank case_upper
        case_lower case_title case_sentence wrap unwrap links_to_md links_to_wiki links_url
        snippet date_insert time_insert date_convert task_toggle task_status task_cancel task_due
        task_scheduled task_start task_created task_priority task_priority_up task_priority_down task_recur todo_cycle
        todo_set todo_priority org_scheduled org_deadline tasks_query tasks_overdue tasks_today tasks_week
        agenda agenda_board plan_view plan_insert plan_shift tasks_archive tasks_sort act_task_toggle
        daily_open weekly_open monthly_open quarterly_open yearly_open periodic_prev periodic_next periodic_up
        calendar on_this_day heatmap journal_feed date_link tag_rename tag_remove tag_merge
        tag_add tag_add_note tags_report tag_notes tag_cloud split_headings extract_selection extract_heading
        move_heading move_selection note_merge merge_notes note_duplicate note_move note_delete_clean note_random
        zettel_new zettel_id folder_note moc_tag insert_index props_set props_remove props_rename
        props_add_item props_remove_item alias_add aliases_from_h1 props_report props_values act_props_notes rename_replace
        rename_affix rename_case rename_from_prop heading_rename sync_name_to_h1 sync_h1_to_name link_mentions autolink
        health_report act_create_note create_missing delete_empty graph_report graph_hubs graph_components graph_path
        graph_related graph_communities graph_distance similar_notes similar_links keywords tag_suggest duplicates_similar
        related_insert vault_stats note_stats word_freq count_selection stats_timeline goal_set goals_report
        goal_progress view_table view_list view_board view_calendar view_gallery view_timeline view_chart
        view_pivot act_set_prop act_view_day view_run views_saved view_delete view_snapshot view_refresh
        view_refresh_all calc calc_insert formula_help relations_report relation_add relation_remove relation_two_way
        query_run query_insert fields_report fields_to_props fields_add kanban_new kanban_add_card kanban_add_column
        kanban_archive kanban_view act_kanban_show act_kanban_move type_new type_apply type_check type_fix
        import_enex import_opml import_csv import_html import_keep import_todotxt import_ics import_vcard
        import_bookmarks import_dayone fix_notion fix_roam fix_logseq fix_joplin fix_bear fix_zettlr
        fix_foam export_opml export_html export_site export_slides export_docx export_epub export_latex
        export_csv export_json export_ics export_txt export_markdown compile_draft hist_list hist_snapshot
        hist_restore hist_deleted hist_clear act_hist_diff act_hist_restore act_hist_undelete encrypt_text decrypt_text
        bib_import bib_cite bib_list bib_bibliography bib_export bib_check srs_new srs_cloze
        srs_cards srs_review srs_stats srs_reset act_srs_show act_srs_grade block_id block_link
        block_check capture bookmark_add bookmark_remove bookmarks search_save searches search_run
        search_delete act_search_run mindmap mindmap_canvas replace_note replace_preview replace_vault diff_notes
        srs_export emoji_replace emoji_insert urls_report progress_insert progress_report table_total
        """.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init)

    static let kotlinOptions = """
        tables toc numhead footnotes callouts format lists linter
        lint_save smart_typo lines convert_links snippets dates modified created
        task_toggle task_dates task_priority task_recur task_done_date task_states task_logseq task_query
        agenda day_planner task_archive task_sort periodic calendar on_this_day heatmap
        journal_feed date_links tag_ops tag_pane note_split note_extract note_merge note_ops
        zettel folder_notes bulk_props props_view bulk_rename headings_sync auto_link health
        graph_stats similar stats goals view_table view_list view_board view_calendar
        view_gallery view_timeline view_chart view_pivot formulas relations view_saved query
        inline_fields kanban_cmds types imp_enex imp_opml imp_csv imp_html imp_keep
        imp_todotxt imp_ics imp_vcard imp_bookmarks imp_dayone fix_notion fix_roam fix_logseq
        fix_joplin fix_bear fix_zettlr fix_foam exp_opml exp_html exp_site exp_slides
        exp_docx exp_epub exp_latex exp_csv exp_json exp_ics exp_txt exp_markdown
        compile hist_auto hist_list hist_snapshot hist_restore hist_deleted hist_clear crypt
        srs_new srs_cards srs_review srs_stats srs_reset bib_import bib_cite bib_list
        bib_bibliography bib_export bib_check block_id block_link block_check capture bookmarks
        searches mindmap replace note_diff srs_export emoji urls task_progress
        """.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init)

    /// Comenzi încă neportate în Swift: niciuna (CmdIo e portat; lista Swift trebuie să fie identică cu cea completă din Kotlin).
    static let notPorted: Set<String> = []

    func testSameCommandsAsKotlin() {
        XCTAssertEqual(Commands.all.map { $0.id }, Self.kotlinCommands.filter { !Self.notPorted.contains($0) })
    }

    func testSameOptionsAsKotlin() {
        XCTAssertEqual(Opts.all.map { $0.id }, Self.kotlinOptions)
        XCTAssertEqual(Opts.all.count, 128)
    }

    func testEveryCommandBelongsToAnOption() {
        let ids = Set(Opts.all.map { $0.id })
        for c in Commands.all { XCTAssertTrue(ids.contains(c.opt), c.id) }
    }
}
