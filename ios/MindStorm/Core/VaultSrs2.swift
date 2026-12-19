import Foundation

// Portul Swift al Srs.kt (2/2): rapoartele sesiunii de învățat, statistici, cartonașele unei note.

extension Srs {
    private static func counts(_ all: [Flash], _ today: String) -> String {
        let nNew = all.filter { $0.sched == nil }.count
        let nDue = all.filter { due($0, today) }.count
        let nMature = all.filter { ($0.sched?.interval ?? 0) >= 21 }.count
        return "\(all.count)|\(nNew)|\(nDue)|\(nMature)"
    }

    /// Prima carte a cozii: întrebarea și butonul „Arată răspunsul”.
    static func review(_ v: Vault, _ deck: String, _ newLimit: Int, _ today: String) -> VReport {
        let all = cards(v, deck)
        let q = queue(all, today, newLimit)
        if q.isEmpty { return VReport(title: "@c_srs_review", blocks: [.h("@t_srs_done"), .h("@t_srs_totals|" + counts(all, today))]) }
        let c = q[0]
        let title = "@t_srs_title|\(q.filter { $0.sched != nil }.count)|\(q.filter { $0.sched == nil }.count)"
        let show = RItem(text: "@t_srs_show", act: Act(cmd: "act_srs_show", args: args(c, deck, String(newLimit))))
        return VReport(title: title, blocks: [.h(c.deck + " · " + Md.baseName(c.path)), .mono(c.front), .l([show])])
    }

    /// Aceeași carte, cu răspunsul și cele patru note (cu intervalul care ar rezulta).
    static func answer(_ c: Flash, _ deck: String, _ newLimit: Int, _ today: String) -> VReport {
        let a = args(c, deck, String(newLimit))
        func g(_ n: Int, _ key: String) -> RItem {
            var aa = a
            aa["grade"] = String(n)
            return RItem(text: "@t_srs_" + key + "|\(next(c.sched, n, today).interval)", act: Act(cmd: "act_srs_grade", args: aa))
        }
        return VReport(title: "@c_srs_review", blocks: [
            .h(c.deck + " · " + Md.baseName(c.path)), .mono(c.front), .mono("–––"), .mono(c.back),
            .l([g(0, "again"), g(1, "hard"), g(2, "good"), g(3, "easy")]),
        ])
    }

    static func stats(_ v: Vault, _ today: String) -> VReport {
        let all = cards(v)
        if all.isEmpty { return VReport(title: "@c_srs_stats", blocks: [.h("@t_srs_none")]) }
        var decks: [String] = []
        for c in all where !decks.contains(where: { TaskKit.eq($0, c.deck) }) { decks.append(c.deck) }
        decks.sort { TaskKit.cmp($0, $1) < 0 }
        var rows: [[String]] = []
        for d in decks {
            let cs = all.filter { TaskKit.eq($0.deck, d) }
            let nNew = cs.filter { $0.sched == nil }.count
            let nDue = cs.filter { due($0, today) }.count
            let nMature = cs.filter { ($0.sched?.interval ?? 0) >= 21 }.count
            rows.append([d, String(cs.count), String(nNew), String(nDue), String(nMature)])
        }
        var fc: [[String]] = []
        for k in 1...7 {
            let d = Dates.shift(today, k)
            fc.append([d, String(all.filter { $0.sched?.due == d }.count)])
        }
        return VReport(title: "@c_srs_stats", blocks: [
            .h("@t_srs_totals|" + counts(all, today)),
            .t(cols: ["@t_col_deck", "@t_col_cards", "@t_col_new", "@t_col_due", "@t_col_mature"], rows: rows, paths: []),
            .h("@t_srs_forecast"),
            .t(cols: ["@t_col_date", "@t_col_due"], rows: fc, paths: []),
        ])
    }

    static func noteReport(_ v: Vault, _ path: String, _ today: String) -> VReport {
        guard let d = deckOf(v, path) else { return VReport(title: "@c_srs_cards", blocks: [.h("@t_srs_no_deck")]) }
        let cs = parse(path, v.text(path) ?? "", d)
        if cs.isEmpty { return VReport(title: "@c_srs_cards", blocks: [.h("@t_srs_none")]) }
        let rows: [[String]] = cs.map { (c: Flash) -> [String] in [KU.lit(c.front, "\n", " "), KU.lit(c.back, "\n", " "), c.sched?.due ?? "—"] }
        return VReport(title: "@c_srs_cards", blocks: [.t(cols: ["@t_col_front", "@t_col_back", "@t_col_due"], rows: rows, paths: [])])
    }
}
