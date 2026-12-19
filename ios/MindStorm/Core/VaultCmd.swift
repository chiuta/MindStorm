import Foundation

// Portul Swift al Options.kt și Commands.kt: opțiunile modului Vault, contextul și rezultatul comenzilor.

/// O funcție a modului Vault care se poate porni sau opri. `id` e și sufixul cheii de traducere `o_<id>`.
struct Opt { let id: String; let group: String; var on: Bool = true }

enum Opts {
    static let groups: [String] = ["edit", "tasks", "periodic", "vault", "analysis", "views", "io", "safety", "learn", "cite"]

    private static func mk(_ group: String, _ ids: [String], off: Set<String> = []) -> [Opt] {
        ids.map { Opt(id: $0, group: group, on: !off.contains($0)) }
    }

    // Aceeași listă și aceeași ordine ca în Options.kt.
    static let all: [Opt] = {
        var l: [Opt] = []
        l += mk("edit", ["tables", "toc", "numhead", "footnotes", "callouts", "format", "lists", "linter", "lint_save", "smart_typo", "lines",
                    "convert_links", "snippets", "dates", "modified", "created"], off: ["lint_save", "modified", "created"])
        l += mk("tasks", ["task_toggle", "task_dates", "task_priority", "task_recur", "task_done_date", "task_states", "task_logseq",
                    "task_query", "agenda", "day_planner", "task_archive", "task_sort"])
        l += mk("periodic", ["periodic", "calendar", "on_this_day", "heatmap", "journal_feed", "date_links"])
        l += mk("vault", ["tag_ops", "tag_pane", "note_split", "note_extract", "note_merge", "note_ops", "zettel", "folder_notes",
                    "bulk_props", "props_view", "bulk_rename", "headings_sync", "auto_link"])
        l += mk("analysis", ["health", "graph_stats", "similar", "stats", "goals"])
        l += mk("views", ["view_table", "view_list", "view_board", "view_calendar", "view_gallery", "view_timeline", "view_chart",
                    "view_pivot", "formulas", "relations", "view_saved", "query", "inline_fields", "kanban_cmds", "types"])
        l += mk("io", ["imp_enex", "imp_opml", "imp_csv", "imp_html", "imp_keep", "imp_todotxt", "imp_ics", "imp_vcard", "imp_bookmarks",
                    "imp_dayone", "fix_notion", "fix_roam", "fix_logseq", "fix_joplin", "fix_bear", "fix_zettlr", "fix_foam", "exp_opml",
                    "exp_html", "exp_site", "exp_slides", "exp_docx", "exp_epub", "exp_latex", "exp_csv", "exp_json", "exp_ics",
                    "exp_txt", "exp_markdown", "compile"])
        l += mk("safety", ["hist_auto", "hist_list", "hist_snapshot", "hist_restore", "hist_deleted", "hist_clear", "crypt"])
        l += mk("learn", ["srs_new", "srs_cards", "srs_review", "srs_stats", "srs_reset"])
        l += mk("cite", ["bib_import", "bib_cite", "bib_list", "bib_bibliography", "bib_export", "bib_check"])
        l += mk("vault", ["block_id", "block_link", "block_check", "capture", "bookmarks", "searches", "mindmap"])
        // înlocuire, comparare, Anki, emoji, adrese web, progres
        l += mk("vault", ["replace"])
        l += mk("analysis", ["note_diff"])
        l += mk("learn", ["srs_export"])
        l += mk("edit", ["emoji"])
        l += mk("analysis", ["urls"])
        l += mk("tasks", ["task_progress"])
        return l
    }()

    static let byId: [String: Opt] = {
        var d: [String: Opt] = [:]
        for o in all { d[o.id] = o }
        return d
    }()
}

/// Alegerile utilizatorului; ce nu a fost atins are valoarea implicită din `Opts`.
final class Options {
    private var m: [String: Bool]

    init(_ initial: [String: Bool] = [:]) { m = initial }

    func on(_ id: String) -> Bool { m[id] ?? (Opts.byId[id]?.on ?? true) }
    func set(_ id: String, _ v: Bool) { m[id] = v }

    func dump() -> String {
        let keys: [String] = m.keys.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) }
        return keys.map { k in k + ":" + ((m[k] ?? false) ? "1" : "0") }.joined(separator: ",")
    }

    static func load(_ s: String) -> Options {
        let o = Options()
        for p in s.components(separatedBy: ",") {
            let kv: [String] = p.components(separatedBy: ":")
            if kv.count == 2 && !kv[0].trimmed.isEmpty { o.set(kv[0], kv[1] == "1") }
        }
        return o
    }
}

/// Un parametru cerut înainte de rularea unei comenzi; `choices` nevid = alegere dintr-o listă.
struct Param { var key: String; var def: String = ""; var choices: [String] = [] }

/// Contextul unei comenzi: vault-ul, nota deschisă (dacă e cazul), selecția (indici în text, în caractere), data și ora curente.
struct Ctx {
    var vault: Vault
    var path: String?
    var text: String
    var s: Int
    var e: Int
    var today: String
    var time: String = "00:00"
    var lang: String = "en"
    var opts: Options
    var clip: String = ""
    /// Traduce un text de raport (`@cheie|arg`); în teste e identitatea.
    var tr: (String) -> String = { $0 }
}

/// Rezultatul unei comenzi; aplicarea lui (în editor, pe disc, în ecran) o face stratul de platformă.
enum Out {
    case edit(String, Int, Int)
    /// `then`: comanda de rulat după aplicare (de ex. refacerea raportului din care s-a făcut atingerea).
    case put(write: [(String, String)] = [], delete: [String] = [], rename: [(String, String)] = [], open: String? = nil, msg: String? = nil, then: Act? = nil)
    case show(VReport)
    case msg(String)
    case share(name: String, bytes: Data, mime: String)
    case clip(String, String?)
    case fail(String)
}

/// `needsNote`: comanda lucrează pe nota deschisă; celelalte merg pe tot vault-ul. `opt`: opțiunea care o activează.
struct Cmd {
    let id: String
    let opt: String
    let needsNote: Bool
    let params: (Ctx) -> [Param]
    let run: (Ctx, [String: String]) -> Out
}

enum Commands {
    // Aceeași ordine ca în Commands.kt: CmdEdit, CmdTasks, CmdPeriodic, CmdOps, CmdAnalysis, CmdViews, CmdIo, CmdSafety, CmdCite, CmdLearn, CmdNav, CmdExtra.
    private static let list: [Cmd] = {
        var l: [Cmd] = []
        CmdEdit.add(&l)
        CmdTasks.add(&l)
        CmdPeriodic.add(&l)
        CmdOps.add(&l)
        CmdAnalysis.add(&l)
        CmdViews.add(&l)
        CmdIo.add(&l)
        CmdSafety.add(&l)
        CmdCite.add(&l)
        CmdLearn.add(&l)
        CmdNav.add(&l)
        CmdExtra.add(&l)
        return l
    }()

    static var all: [Cmd] { list }

    static func find(_ id: String) -> Cmd? { list.first { $0.id == id } }

    /// Comenzile disponibile: opțiunea pornită și nota deschisă dacă e nevoie; id-urile „act_…” sunt acțiuni interne (din rapoarte), nu apar în paletă.
    static func available(_ opts: Options, hasNote: Bool) -> [Cmd] {
        list.filter { opts.on($0.opt) && (hasNote || !$0.needsNote) && !$0.id.hasPrefix("act_") }
    }

    /// Kotlin prinde excepțiile (selecție în afara textului) și întoarce Fail; în Swift o selecție invalidă se refuză dinainte.
    static func run(_ id: String, _ ctx: Ctx, _ args: [String: String]) -> Out {
        guard let c = find(id) else { return .fail("?") }
        if c.needsNote && ctx.path == nil { return .fail("?") }
        if c.needsNote && (ctx.s < 0 || ctx.e < ctx.s || ctx.e > ctx.text.count) { return .fail("?") }
        return c.run(ctx, args)
    }
}
