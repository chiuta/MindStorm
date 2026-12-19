import Foundation

// Portul Swift al Views.kt (3/4): cronologie, grafic, tabel pivot, interogare și rularea după tip.
// Rotunjirile (`Math.round`) și conversiile Long→Int sunt cele din Kotlin; lățimile se măsoară în unități UTF-16.

extension Views {
    private struct TRow { let p: String; let s: Int; let e: Int; let sd: String; let ed: String }

    private static func l2i(_ x: Int) -> Int { Int(Int32(truncatingIfNeeded: x)) }

    private static func padTo(_ s: String, _ w: Int) -> String {
        let t = TaskKit.len(s) > w ? TaskKit.sub(s, 0, w - 1) + "…" : s
        return t + String(repeating: " ", count: max(0, w - TaskKit.len(t)))
    }

    // ------------------------------------------------------------------ cronologie

    static func timeline(_ c: Ctx, _ m: [String: String]) throws -> VReport {
        let title = "@c_view_timeline"
        let env = Env(c.vault, c.today, c.lang)
        let sc = try parseCol(a(m, "date").isEmpty ? "start" : a(m, "date"))
        let ec = try parseCol(a(m, "end").isEmpty ? "end" : a(m, "end"))
        let paths = try select(c.vault, m, env, [sc, ec])
        var rows: [TRow] = []
        for p in paths {
            guard let s = dates(cell(sc, p, env)).first else { continue }
            let e = dates(cell(ec, p, env)).first ?? s
            var x = DateX.ed(s) ?? 0, y = DateX.ed(e) ?? 0
            var sd = s, ed = e
            if y < x { swap(&x, &y); swap(&sd, &ed) }
            rows.append(TRow(p: p, s: x, e: y, sd: sd, ed: ed))
        }
        if rows.isEmpty { return none(title) }
        let keys = try sortKeys(a(m, "sort"), [sc, ec])
        let ordered = keys.isEmpty ? KA.sorted(rows) { r1, r2 in r1.s != r2.s ? KA.ci(r1.s, r2.s) : KA.cmp(r1.p, r2.p) } : rows
        let lo = ordered.map { $0.s }.min() ?? 0, hi = ordered.map { $0.e }.max() ?? 0
        let span = hi - lo + 1
        let w = 36
        func pos(_ d: Int) -> Int { Formula.clamp((d - lo) * w / span, 0, w - 1) }
        let nameW = Formula.clamp(ordered.map { TaskKit.len(Md.baseName($0.p)) }.max() ?? 4, 4, 18)
        let a0 = DateX.str(lo), b0 = DateX.str(hi)
        var sb = String(repeating: " ", count: nameW + 1) + a0 + String(repeating: " ", count: max(w - a0.count - b0.count, 1)) + b0 + "\n"
        if let te = DateX.ed(c.today), te >= lo && te <= hi {
            sb += String(repeating: " ", count: nameW + 1) + String(repeating: " ", count: pos(te)) + "▼ " + c.today + "\n"
        }
        for r in ordered {
            let s = pos(r.s)
            let e = max(s, Formula.clamp((r.e - lo + 1) * w / span, 1, w) - 1)
            sb += padTo(Md.baseName(r.p), nameW) + " " + String(repeating: "░", count: s) + String(repeating: "█", count: e - s + 1)
                + String(repeating: "░", count: w - 1 - e) + "\n"
        }
        let items = ordered.map { RItem(text: raw(Md.baseName($0.p)), path: $0.p, sub: $0.sd == $0.ed ? $0.sd : $0.sd + " → " + $0.ed) }
        return VReport(title: title, blocks: [.mono(KA.trimEnd(sb)), .l(items)])
    }

    // ------------------------------------------------------------------ grafic

    static func f2(_ d: Double) -> String { Fields.num(Double(KA.mathRound(d * 100)) / 100.0) }

    static func chart(_ c: Ctx, _ m: [String: String]) throws -> Out {
        let title = "@c_view_chart"
        let g = a(m, "group")
        if g.isEmpty { return .fail("@m_no_group") }
        let env = Env(c.vault, c.today, c.lang)
        let gc = try parseCol(g)
        let vc: VCol? = a(m, "value").isEmpty ? nil : try parseCol(a(m, "value"))
        let op = a(m, "op").isEmpty ? "count" : a(m, "op")
        let kind = a(m, "kind").isEmpty ? "bar" : a(m, "kind")
        let paths = try select(c.vault, m, env, [gc] + (vc.map { [$0] } ?? []))
        if paths.isEmpty { return .show(none(title)) }
        var map = OGroups<FV>()
        for p in paths { for k in groupKeys(cell(gc, p, env)) { map.add(k, vc.map { cell($0, p, env) } ?? .s(p)) } }
        var entries: [(String, Double)] = []
        for k in map.keys {
            let vals = map.get(k)
            entries.append((k, vc == nil ? Double(vals.count) : (Fields.number(try Agg.apply(op, vals)) ?? 0.0)))
        }
        let sort = KU.lower(a(m, "sort").isEmpty ? (kind == "line" ? "key" : "-value") : a(m, "sort"))
        switch sort {
        case "value":
            entries = KA.sorted(entries) { x, y in let d = KU.cmpDouble(x.1, y.1); return d != 0 ? d : cmpKey(.s(x.0), .s(y.0), false) }
        case "-value", "value_desc":
            entries = KA.sorted(entries) { x, y in let d = KU.cmpDouble(y.1, x.1); return d != 0 ? d : cmpKey(.s(x.0), .s(y.0), false) }
        case "-key", "key_desc":
            entries = KA.sorted(entries) { x, y in cmpKey(.s(x.0), .s(y.0), true) }
        default:
            entries = KA.sorted(entries) { x, y in cmpKey(.s(x.0), .s(y.0), false) }
        }
        let labelW = Formula.clamp(entries.map { TaskKit.len($0.0.isEmpty ? "—" : $0.0) }.max() ?? 1, 1, 16)
        let total = entries.reduce(0.0) { $0 + $1.1 }
        let maxV = Formula.kmax(entries.map { $0.1 })
        let w = 24
        var sb = ""
        if kind == "line" {
            let lo = Formula.kmin(entries.map { $0.1 })
            let ticks = Array("▁▂▃▄▅▆▇█")
            let spark = entries.map { e -> Character in
                maxV == lo ? ticks[3] : ticks[Formula.clamp(l2i(KA.mathRound((e.1 - lo) / (maxV - lo) * 7)), 0, 7)]
            }
            sb += String(spark) + "\n"
            for e in entries { sb += padTo(e.0.isEmpty ? "—" : e.0, labelW) + "  " + f2(e.1) + "\n" }
        } else {
            for e in entries {
                let share = total == 0.0 ? 0.0 : e.1 / total
                let len = kind == "pie" ? l2i(KA.mathRound(share * Double(w))) : (maxV <= 0.0 ? 0 : l2i(KA.mathRound(e.1 / maxV * Double(w))))
                let bar = String(repeating: "█", count: Formula.clamp(len, 0, w)) + String(repeating: "░", count: Formula.clamp(w - len, 0, w))
                sb += padTo(e.0.isEmpty ? "—" : e.0, labelW) + " " + bar + " "
                sb += kind == "pie" ? String(KA.mathRound(share * 100)) + "%  (" + f2(e.1) + ")" : f2(e.1)
                sb += "\n"
            }
        }
        return .show(VReport(title: title, blocks: [.mono(KA.trimEnd(sb))]))
    }

    // ------------------------------------------------------------------ pivot

    static func pivot(_ c: Ctx, _ m: [String: String]) throws -> Out {
        let title = "@c_view_pivot"
        if a(m, "rows").isEmpty || a(m, "columns").isEmpty { return .fail("@m_no_group") }
        let env = Env(c.vault, c.today, c.lang)
        let rc = try parseCol(a(m, "rows")), cc = try parseCol(a(m, "columns"))
        let vc: VCol? = a(m, "value").isEmpty ? nil : try parseCol(a(m, "value"))
        let op = a(m, "op").isEmpty ? "count" : a(m, "op")
        let paths = try select(c.vault, m, env, [rc, cc] + (vc.map { [$0] } ?? []))
        if paths.isEmpty { return .show(none(title)) }
        var cells = OGroups<FV>()
        var rks: [String] = [], cks: [String] = []
        var rs = Set<TaskKit.K16>(), cs = Set<TaskKit.K16>()
        for p in paths {
            let v: FV = vc.map { cell($0, p, env) } ?? .s(p)
            for r in groupKeys(cell(rc, p, env)) {
                for k in groupKeys(cell(cc, p, env)) {
                    if rs.insert(TaskKit.K16(r)).inserted { rks.append(r) }
                    if cs.insert(TaskKit.K16(k)).inserted { cks.append(k) }
                    cells.add(r + "\u{1f}" + k, v)
                }
            }
        }
        let rows = KA.sorted(rks) { cmpKey(.s($0), .s($1), false) }
        let colsK = KA.sorted(cks) { cmpKey(.s($0), .s($1), false) }
        func fmt(_ vals: [FV]) throws -> String {
            if vals.isEmpty { return "" }
            let r = try Agg.apply(op, vals)
            if case .n(let d) = r { return Fields.show(.n(Double(KA.mathRound(d * 100)) / 100.0)) }
            return Fields.show(r)
        }
        var body: [[String]] = []
        for r in rows {
            var all: [FV] = []
            var line: [String] = [r.isEmpty ? "—" : r]
            for k in colsK {
                let l = cells.get(r + "\u{1f}" + k)
                all += l
                line.append(try fmt(l))
            }
            line.append(try fmt(all))
            body.append(line)
        }
        var foot: [String] = ["Σ"]
        var every: [FV] = []
        for k in colsK {
            var l: [FV] = []
            for r in rows { l += cells.get(r + "\u{1f}" + k) }
            every += l
            foot.append(try fmt(l))
        }
        foot.append(try fmt(every))
        body.append(foot)
        let hd = [raw(rc.label)] + colsK.map { raw($0.isEmpty ? "—" : $0) } + ["@t_col_total"]
        return .show(VReport(title: title, blocks: [.t(cols: hd, rows: body, paths: [])]))
    }

    // ------------------------------------------------------------------ interogare

    static func query(_ c: Ctx, _ q: String) -> Out {
        let r: QueryResult
        do { r = try VQuery.run(c.vault, q) } catch { return .fail("@m_bad_query") }
        let title = "@c_view_query"
        if r.rows.isEmpty { return .show(none(title)) }
        switch r.kind {
        case "table":
            return .show(VReport(title: title, blocks: [.t(cols: r.columns.map { raw($0) }, rows: r.rows, paths: r.paths.map { Optional($0) })]))
        case "tasks":
            return .show(VReport(title: title, blocks: [.l(r.rows.enumerated().map { (i, row) in RItem(text: raw(row[0]), path: r.paths[i], sub: raw(row[1])) })]))
        default:
            return .show(VReport(title: title, blocks: [.l(r.paths.map { RItem(text: raw(Md.baseName($0)), path: $0) })]))
        }
    }

    // ------------------------------------------------------------------ rulare după tip

    /// Doar `FormulaError` se prinde aici; celelalte excepții ajung la `Commands.run` (în Swift: învelișul comenzilor), ca în Kotlin.
    static func run(_ type: String, _ c: Ctx, _ m: [String: String], _ again: Act) throws -> Out {
        do {
            switch type {
            case "table": return .show(try table(c, m))
            case "list": return .show(try list(c, m, false))
            case "gallery": return .show(try list(c, m, true))
            case "board": return try board(c, m, again)
            case "calendar": return .show(try calendar(c, m, again))
            case "timeline": return .show(try timeline(c, m))
            case "chart": return try chart(c, m)
            case "pivot": return try pivot(c, m)
            case "query": return query(c, a(m, "query"))
            default: return .fail("?")
            }
        } catch let e as FormulaError {
            return .fail("@m_bad_formula|" + arg(e.message))
        }
    }
}
