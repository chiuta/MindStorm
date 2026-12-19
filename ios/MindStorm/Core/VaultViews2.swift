import Foundation

// Portul Swift al Views.kt (2/4): tabel, listă și galerie, tablă, calendar. Fiecare vedere întoarce un raport (sau `Out`).

extension Views {
    private static let reWikiX = TaskKit.Rx("!?\\[\\[([^\\]|]*\\|)?([^\\]]*)\\]\\]")
    private static let reMdChars = TaskKit.Rx("[*_`>]")

    // ------------------------------------------------------------------ tabel

    static func table(_ c: Ctx, _ m: [String: String]) throws -> VReport {
        let title = "@c_view_table"
        let env = Env(c.vault, c.today, c.lang)
        let user = try cols(m)
        let sh = shown(user)
        let paths = try select(c.vault, m, env, sh)
        if paths.isEmpty { return none(title) }
        func block(_ ps: [String]) -> RB {
            .t(cols: sh.map { TaskKit.starts($0.label, "@") ? $0.label : raw($0.label) },
               rows: ps.map { p in sh.map { x in Fields.show(cell(x, p, env)) } }, paths: ps.map { Optional($0) })
        }
        var blocks: [RB] = []
        let g = a(m, "group")
        if g.isEmpty { blocks.append(block(paths)) } else {
            let gc = try parseCol(g)
            for (k, ps) in groups(paths, gc, env, a(m, "order")) { blocks.append(.h(head(k, ps.count))); blocks.append(block(ps)) }
        }
        let op = a(m, "summary")
        if !op.isEmpty && op != "none" {
            var items: [RItem] = []
            for x in sh {
                if isName(x) { continue }
                let vals = paths.map { cell(x, $0, env) }
                if numericOps.contains(op) && !vals.contains(where: { Fields.number($0) != nil }) { continue }
                if dateOps.contains(op) && !vals.contains(where: { Fields.date($0) != nil }) { continue }
                let r = (try? Agg.apply(op, vals)) ?? .null
                items.append(RItem(text: raw(x.label), sub: "@t_op_" + op + "|" + arg(Fields.show(r))))
            }
            if !items.isEmpty { blocks.append(.l(items)) }
        }
        return VReport(title: title, blocks: blocks)
    }

    // ------------------------------------------------------------------ listă și galerie

    static func excerpt(_ v: Vault, _ p: String) -> String {
        for l in TaskKit.nl(Md.body(v.text(p) ?? "")) {
            let t = KA.trim(l)
            if t.isEmpty || TaskKit.starts(t, "#") || TaskKit.starts(t, "---") || TaskKit.starts(t, "%%") || TaskKit.starts(t, "```") { continue }
            let s = KA.trim(reMdChars.replace(reWikiX.replace(t) { $0.g[2] }, with: ""))
            if s.isEmpty { continue }
            return TaskKit.len(s) > 120 ? TaskKit.sub(s, 0, 117) + "…" : s
        }
        return ""
    }

    static func list(_ c: Ctx, _ m: [String: String], _ gallery: Bool) throws -> VReport {
        let title = gallery ? "@c_view_gallery" : "@c_view_list"
        let env = Env(c.vault, c.today, c.lang)
        let user = try cols(m)
        let paths = try select(c.vault, m, env, shown(user))
        if paths.isEmpty { return none(title) }
        func items(_ ps: [String]) -> RB {
            .l(ps.map { p in
                var sub = parts(user, p, env)
                if gallery {
                    let e = excerpt(c.vault, p)
                    if !e.isEmpty { sub = sub.isEmpty ? e : sub + "\n" + e }
                }
                return RItem(text: raw(Md.baseName(p)), path: p, sub: raw(sub))
            })
        }
        var blocks: [RB] = []
        let g = a(m, "group")
        if g.isEmpty { blocks.append(items(paths)) } else {
            for (k, ps) in groups(paths, try parseCol(g), env, a(m, "order")) { blocks.append(.h(head(k, ps.count))); blocks.append(items(ps)) }
        }
        return VReport(title: title, blocks: blocks)
    }

    // ------------------------------------------------------------------ tablă

    static func board(_ c: Ctx, _ m: [String: String], _ again: Act) throws -> Out {
        let title = "@c_view_board"
        let g = a(m, "group")
        if g.isEmpty { return .fail("@m_no_group") }
        let env = Env(c.vault, c.today, c.lang)
        let gc = try parseCol(g)
        let user = try cols(m)
        let paths = try select(c.vault, m, env, shown(user))
        if paths.isEmpty { return .show(none(title)) }
        let gs = groups(paths, gc, env, a(m, "order"))
        let keys = gs.map { $0.0 }
        let gname = gc.name ?? ""
        let movable = gc.name != nil && !TaskKit.starts(KU.lower(gname), "file.")
        let cards: [(String, [RItem])] = gs.map { (k, ps) in
            let i = keys.firstIndex(where: { TaskKit.eq($0, k) }) ?? 0
            let next = keys[(i + 1) % keys.count]
            return (k.isEmpty ? "@t_none" : raw(k), ps.map { p in
                let multi = cell(gc, p, env).isList
                var act: Act? = nil
                if movable && !multi && keys.count > 1 {
                    var ag = again.args
                    ag["cmd"] = again.cmd
                    act = Act(cmd: "act_set_prop", args: ["path": p, "key": gname, "value": next, "again": enc(ag)])
                }
                return RItem(text: raw(Md.baseName(p)), path: p, sub: raw(parts(user, p, env, gc)), act: act)
            })
        }
        var blocks: [RB] = []
        if movable && keys.count > 1 { blocks.append(.l([RItem(text: "@t_board_hint")])) }
        blocks.append(.board(cards))
        return .show(VReport(title: title, blocks: blocks))
    }

    // ------------------------------------------------------------------ calendar

    static func dates(_ x: FV) -> [String] { (x.list ?? [x]).compactMap { Fields.date($0) } }

    static func calendar(_ c: Ctx, _ m: [String: String], _ again: Act) throws -> VReport {
        let title = "@c_view_calendar"
        let env = Env(c.vault, c.today, c.lang)
        let dc = try parseCol(a(m, "date").isEmpty ? "date" : a(m, "date"))
        let start = Periodic.month(a(m, "month"), c.today) ?? DateX.startOfMonth(c.today)
        guard let cd = DateX.parse(start) else { throw KException(message: "java.lang.NullPointerException") }
        let ym = TaskKit.sub(start, 0, 7)
        let paths = try select(c.vault, m, env, [dc])
        var byDay = OGroups<String>()
        for p in paths {
            for d in dates(cell(dc, p, env)) where TaskKit.starts(d, ym) {
                if !byDay.get(d).contains(where: { TaskKit.eq($0, p) }) { byDay.add(d, p) }
            }
        }
        var cells: [RCell] = []
        for _ in 0..<(DateX.weekday(start) - 1) { cells.append(RCell(label: "")) }
        for d in 1...DateX.daysIn(cd.y, cd.m) {
            let date = ym + "-" + DateX.pad(d, 2)
            let l = byDay.get(date)
            let act: Act? = l.count > 1 ? Act(cmd: "act_view_day", args: ["date": date, "ids": l.joined(separator: "\u{1e}")]) : nil
            cells.append(RCell(label: date == c.today ? "[\(d)]" : String(d), count: l.count, path: l.count == 1 ? l[0] : nil, act: act))
        }
        func nav(_ delta: Int) -> Act {
            var ag = again.args
            ag["month"] = TaskKit.sub(DateX.startOfMonth(DateX.addMonths(start, delta)), 0, 7)
            return Act(cmd: again.cmd, args: ag)
        }
        let listItems = KA.sorted(byDay.keys) { KA.cmp($0, $1) }.flatMap { d in byDay.get(d).map { p in RItem(text: raw(Md.baseName(p)), path: p, sub: d) } }
        var thisArgs = again.args
        thisArgs["month"] = ""
        var blocks: [RB] = []
        blocks.append(.h("@t_my|@t_m\(cd.m)|" + String(cd.y)))
        blocks.append(.grid(head: (1...7).map { "@t_wd\($0)" }, cells: cells))
        blocks.append(.l([RItem(text: "@t_prev_month", act: nav(-1)), RItem(text: "@t_next_month", act: nav(1)),
                          RItem(text: "@t_this_month", act: Act(cmd: again.cmd, args: thisArgs))]))
        if !listItems.isEmpty { blocks.append(.l(listItems)) }
        return VReport(title: title, blocks: blocks)
    }

    static func day(_ c: Ctx, _ m: [String: String]) -> VReport {
        let ids = (m["ids"] ?? "").components(separatedBy: "\u{1e}").filter { !$0.isEmpty && c.vault.text($0) != nil }
        return VReport(title: "@c_view_calendar", blocks: [.h(a(m, "date")), .l(ids.map { RItem(text: raw(Md.baseName($0)), path: $0) })])
    }
}
