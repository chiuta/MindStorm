import Foundation

// Portul Swift al obiectului CmdExtra din CmdExtra.kt: înlocuire, comparare de note, export Anki, emoji, adrese web,
// progresul sarcinilor, totaluri în tabele. Pozițiile (selecția și cele din Out.edit) sunt offseturi de Character, ca în restul bazei.

enum CmdExtra {
    private static let noParams: (Ctx) -> [Param] = { (_: Ctx) -> [Param] in [] }
    private static let YESNO: [String] = ["no", "yes"]

    private static func note(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: true, params: params, run: run))
    }

    private static func glob(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: false, params: params, run: run))
    }

    private static func arg(_ a: [String: String], _ k: String) -> String { TaskKit.trim(a[k] ?? "") }
    private static func raw(_ a: [String: String], _ k: String) -> String { a[k] ?? "" }

    /// `removeSuffix(".md")` pe unități UTF-16.
    private static func noMd(_ p: String) -> String { TaskKit.ends(p, ".md") ? TaskKit.sub(p, 0, TaskKit.len(p) - 3) : p }

    private static let replaceNoteParams: (Ctx) -> [Param] = { (_: Ctx) -> [Param] in
        [Param(key: "find"), Param(key: "replace"), Param(key: "regex", def: "no", choices: YESNO), Param(key: "case", def: "no", choices: YESNO)]
    }

    private static let replaceVaultParams: (Ctx) -> [Param] = { (_: Ctx) -> [Param] in
        [Param(key: "find"), Param(key: "replace"), Param(key: "regex", def: "no", choices: YESNO), Param(key: "case", def: "no", choices: YESNO),
         Param(key: "folder")]
    }

    private static func rx(_ a: [String: String]) throws -> NSRegularExpression {
        try FindReplace.regex(raw(a, "find"), arg(a, "regex") == "yes", arg(a, "case") == "yes")
    }

    private static func inFolder(_ p: String, _ folder: String) -> Bool {
        let f = OT.trimC(TaskKit.trim(folder), "/")
        return f.isEmpty || TaskKit.starts(p, f + "/")
    }

    /// Partea din text pe care lucrează comanda: selecția, sau tot textul dacă nu e selecție.
    private static func part(_ c: Ctx) -> String { c.s != c.e ? KU.sub(Array(c.text), c.s, c.e) : c.text }

    /// Pune înapoi partea schimbată `nt`: în selecție (care rămâne selectată), sau ca text întreg cu selecția limitată la el.
    private static func putBack(_ c: Ctx, _ nt: String) -> Out {
        let n = nt.count
        if c.s != c.e {
            let ch = Array(c.text)
            return .edit(KU.sub(ch, 0, c.s) + nt + KU.sub(ch, c.e, ch.count), c.s, c.s + n)
        }
        return .edit(nt, min(c.s, n), min(c.e, n))
    }

    /// Rândurile unui tabel de grupuri: întâi cele mai multe, apoi după cheie (ordinea `compareBy({ -size }, { key })`).
    private static func bySize(_ a: (key: String, items: [Urls.Use]), _ b: (key: String, items: [Urls.Use])) -> Bool {
        a.items.count != b.items.count ? a.items.count > b.items.count : OT.less(a.key, b.key)
    }

    static func add(_ l: inout [Cmd]) {
        addReplace(&l)
        addRest(&l)
    }

    private static func addReplace(_ l: inout [Cmd]) {
        // ---- înlocuire ----
        note(&l, "replace_note", "replace", replaceNoteParams) { (c: Ctx, a: [String: String]) -> Out in
            if raw(a, "find").isEmpty { return .fail("@m_no_find") }
            do {
                let r = try rx(a)
                let (nt, n) = try FindReplace.apply(part(c), r, raw(a, "replace"), arg(a, "regex") != "yes")
                return n == 0 ? .fail("@m_nothing_changed") : putBack(c, nt)
            } catch { return .fail("@m_bad_pattern") }
        }

        glob(&l, "replace_preview", "replace", replaceVaultParams) { (c: Ctx, a: [String: String]) -> Out in
            if raw(a, "find").isEmpty { return .fail("@m_no_find") }
            do {
                let r = try rx(a)
                var rows: [RItem] = []
                var total = 0
                for p in c.vault.paths {
                    if !inFolder(p, arg(a, "folder")) { continue }
                    guard let t = c.vault.text(p) else { continue }
                    let (_, n) = try FindReplace.apply(t, r, raw(a, "replace"), arg(a, "regex") != "yes")
                    if n == 0 { continue }
                    total += n
                    rows.append(RItem(text: noMd(p), path: p, sub: String(n) + "× " + FindReplace.excerpt(t, r)))
                }
                if rows.isEmpty { return .fail("@m_nothing_changed") }
                let blocks: [RB] = [
                    .h("@t_replace_found|\(total)|\(rows.count)"),
                    .l([RItem(text: "@t_replace_apply", act: Act(cmd: "replace_vault", args: a))]),
                    .l(rows),
                ]
                return .show(VReport(title: "@c_replace_preview", blocks: blocks))
            } catch { return .fail("@m_bad_pattern") }
        }

        glob(&l, "replace_vault", "replace", replaceVaultParams) { (c: Ctx, a: [String: String]) -> Out in
            if raw(a, "find").isEmpty { return .fail("@m_no_find") }
            do {
                let r = try rx(a)
                var writes: [(String, String)] = []
                var total = 0
                for p in c.vault.paths {
                    if !inFolder(p, arg(a, "folder")) { continue }
                    guard let t = c.vault.text(p) else { continue }
                    let (nt, n) = try FindReplace.apply(t, r, raw(a, "replace"), arg(a, "regex") != "yes")
                    if n == 0 || TaskKit.eq(nt, t) { continue }
                    total += n
                    writes.append((p, nt))
                }
                return writes.isEmpty ? .fail("@m_nothing_changed") : .put(write: writes, msg: "@m_replaced|\(total)|\(writes.count)")
            } catch { return .fail("@m_bad_pattern") }
        }

        // ---- compararea a două note ----
        note(&l, "diff_notes", "note_diff", { (c: Ctx) -> [Param] in
            let others: [String] = c.vault.paths.filter { (p: String) -> Bool in c.path.map { !TaskKit.eq($0, p) } ?? true }.map { noMd($0) }
            return [Param(key: "other", def: "", choices: [""] + others)]
        }) { (c: Ctx, a: [String: String]) -> Out in
            guard let op = c.vault.resolve(arg(a, "other"), from: c.path), let other = c.vault.text(op) else { return .fail("@m_no_note") }
            let diff = LineDiff.lines(c.text, other)
            let (add, del) = LineDiff.stat(diff)
            let blocks: [RB] = (add == 0 && del == 0)
                ? [.h("@t_diff_same")]
                : [.h("@t_diff_head|\(Md.baseName(op))|\(add)|\(del)"), .diff(LineDiff.context(diff))]
            return .show(VReport(title: "@c_diff_notes", blocks: blocks))
        }

        // ---- export pentru Anki ----
        glob(&l, "srs_export", "srs_export", { (c: Ctx) -> [Param] in [Param(key: "deck", def: "", choices: [""] + Srs.decks(c.vault))] }) { (c: Ctx, a: [String: String]) -> Out in
            let cards = Srs.cards(c.vault, arg(a, "deck"))
            if cards.isEmpty { return .fail("@m_no_cards") }
            return .share(name: "flashcards.txt", bytes: Data(AnkiExport.tsv(cards).utf8), mime: "text/tab-separated-values")
        }
    }

    private static func addRest(_ l: inout [Cmd]) {
        // ---- emoji ----
        note(&l, "emoji_replace", "emoji", noParams) { (c: Ctx, _: [String: String]) -> Out in
            let (nt, n) = Emoji.replace(part(c))
            return n == 0 ? .fail("@m_nothing_changed") : putBack(c, nt)
        }

        note(&l, "emoji_insert", "emoji", { (_: Ctx) -> [Param] in [Param(key: "name")] }) { (c: Ctx, a: [String: String]) -> Out in
            let q = KU.lower(OT.trimC(arg(a, "name"), ":"))
            var key = q
            if Emoji.table[q] == nil {
                guard let f = Emoji.find(q).first else { return .fail("@m_no_find") }
                key = f
            }
            let e = Emoji.table[key] ?? ""
            let ch = Array(c.text)
            return .edit(KU.sub(ch, 0, c.s) + e + KU.sub(ch, c.e, ch.count), c.s + e.count, c.s + e.count)
        }

        // ---- adrese web ----
        glob(&l, "urls_report", "urls", noParams) { (c: Ctx, _: [String: String]) -> Out in
            let uses = Urls.all(c.vault)
            if uses.isEmpty { return .fail("@m_urls_none") }
            let byUrl = OT.sorted(ExtraKit.group(uses) { (u: Urls.Use) -> String in u.url }, bySize)
            let rows: [(String, Int, String)] = byUrl.map { (g: (key: String, items: [Urls.Use])) -> (String, Int, String) in (g.key, g.items.count, g.items[0].path) }
            let sites = Array(OT.sorted(ExtraKit.group(uses) { (u: Urls.Use) -> String in Urls.host(u.url) }, bySize).prefix(30))
            let table1: [[String]] = rows.map { (r: (String, Int, String)) -> [String] in [r.0, String(r.1), noMd(r.2)] }
            let paths1: [String?] = rows.map { (r: (String, Int, String)) -> String? in r.2 }
            let table2: [[String]] = sites.map { (g: (key: String, items: [Urls.Use])) -> [String] in [g.key, String(g.items.count)] }
            let blocks: [RB] = [
                .h("@t_urls_head|\(uses.count)|\(byUrl.count)|\(Set(uses.map { $0.path }).count)"),
                .t(cols: ["@t_col_url", "@t_col_uses", "@t_col_note"], rows: table1, paths: paths1),
                .h("@t_urls_sites"),
                .t(cols: ["@t_col_domain", "@t_col_uses"], rows: table2, paths: []),
            ]
            return .show(VReport(title: "@c_urls_report", blocks: blocks))
        }

        // ---- progresul sarcinilor ----
        note(&l, "progress_insert", "task_progress", { (_: Ctx) -> [Param] in [Param(key: "part", def: "note", choices: ["note", "section"])] }) { (c: Ctx, a: [String: String]) -> Out in
            let ch = Array(c.text)
            var line = 0
            for x in ch[0..<min(max(c.s, 0), ch.count)] where x == "\n" || x == "\r\n" { line += 1 }
            var p = Progress.count(c.text)
            if arg(a, "part") == "section" {
                let (f, t) = Progress.section(c.text, line)
                p = Progress.count(c.text, f, t)
            }
            if p.total == 0 { return .fail("@m_not_task") }
            let ins = Progress.line(p)
            return .edit(KU.sub(ch, 0, c.s) + ins + KU.sub(ch, c.e, ch.count), c.s + ins.count, c.s + ins.count)
        }

        glob(&l, "progress_report", "task_progress", noParams) { (c: Ctx, _: [String: String]) -> Out in
            var rows: [(String, Progress.P)] = []
            for p in c.vault.paths {
                let x = Progress.count(c.vault.text(p) ?? "")
                if x.total > 0 { rows.append((p, x)) }
            }
            rows = OT.sorted(rows) { (a: (String, Progress.P), b: (String, Progress.P)) -> Bool in
                let ra = -(a.1.total - a.1.done)
                let rb = -(b.1.total - b.1.done)
                return ra != rb ? ra < rb : OT.less(a.0, b.0)
            }
            if rows.isEmpty { return .fail("@m_progress_none") }
            let sum = Progress.P(rows.reduce(0) { (s: Int, r: (String, Progress.P)) -> Int in s + r.1.done }, rows.reduce(0) { (s: Int, r: (String, Progress.P)) -> Int in s + r.1.total })
            let cells: [[String]] = rows.map { (r: (String, Progress.P)) -> [String] in
                [noMd(r.0), String(r.1.done), String(r.1.total), String(r.1.pct) + "%", Progress.bar(r.1)]
            }
            let paths: [String?] = rows.map { (r: (String, Progress.P)) -> String? in r.0 }
            let blocks: [RB] = [
                .h(Progress.line(sum)),
                .t(cols: ["@t_col_note", "@t_col_done", "@t_col_total", "@t_col_pct", "@t_col_bar"], rows: cells, paths: paths),
            ]
            return .show(VReport(title: "@c_progress_report", blocks: blocks))
        }

        // ---- rând de totaluri într-un tabel ----
        note(&l, "table_total", "tables", { (_: Ctx) -> [Param] in [Param(key: "op", def: "sum", choices: ["sum", "avg", "min", "max", "count"])] }) { (c: Ctx, a: [String: String]) -> Out in
            guard let e = Tables.total(c.text, c.s, arg(a, "op")) else { return .fail("@m_no_table") }
            return .edit(e.text, e.s, e.e)
        }
    }
}
