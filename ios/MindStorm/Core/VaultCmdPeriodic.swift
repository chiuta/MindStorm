import Foundation

// Portul Swift al CmdPeriodic.kt: note periodice, calendar, „în această zi”, hartă de activitate, jurnal, legături la date.
// Comenzile se adaugă cu instrucțiuni separate, în aceeași ordine ca în Kotlin; pozițiile din text sunt în caractere, ca în VaultCmdEdit.

enum CmdPeriodic {
    private static let noParams: (Ctx) -> [Param] = { _ in [] }

    private static func note(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: true, params: params, run: run))
    }

    private static func glob(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: false, params: params, run: run))
    }

    /// Rezultat de editare cu pozițiile (în caractere) limitate la text.
    private static func edited(_ t: String, _ s: Int, _ e: Int) -> Out {
        let n = t.count
        return .edit(t, min(max(s, 0), n), min(max(e, 0), n))
    }

    private static func open(_ c: Ctx, _ k: PKind, _ date: String) -> Out {
        let (p, text) = Periodic.ensure(c.vault, k, date, c.time, c.lang)
        guard let t = text else { return .put(open: p) }
        return .put(write: [(p, t)], open: p)
    }

    private static func dateOf(_ c: Ctx, _ a: [String: String]) -> String? {
        var p = TaskKit.trim(a["when"] ?? "today")
        if p.isEmpty { p = "today" }
        if DateX.parse(p) != nil { return p }
        return DateX.natural(p, c.today)
    }

    private static func openCmd(_ l: inout [Cmd], _ id: String, _ k: PKind) {
        glob(&l, id, "periodic", { (_: Ctx) -> [Param] in [Param(key: "when", def: "today")] }) { (c: Ctx, a: [String: String]) -> Out in
            guard let d = dateOf(c, a) else { return .fail("@m_bad_date") }
            return open(c, k, d)
        }
    }

    static func add(_ l: inout [Cmd]) {
        addOpen(&l)
        addViews(&l)
        addDateLink(&l)
    }

    private static func addOpen(_ l: inout [Cmd]) {
        openCmd(&l, "daily_open", .day)
        openCmd(&l, "weekly_open", .week)
        openCmd(&l, "monthly_open", .month)
        openCmd(&l, "quarterly_open", .quarter)
        openCmd(&l, "yearly_open", .year)

        note(&l, "periodic_prev", "periodic", noParams) { (c: Ctx, _: [String: String]) -> Out in
            guard let (k, d) = Periodic.parse(c.path ?? "") else { return .fail("@m_not_periodic") }
            return open(c, k, Periodic.neighbor(k, d, -1))
        }
        note(&l, "periodic_next", "periodic", noParams) { (c: Ctx, _: [String: String]) -> Out in
            guard let (k, d) = Periodic.parse(c.path ?? "") else { return .fail("@m_not_periodic") }
            return open(c, k, Periodic.neighbor(k, d, 1))
        }
        note(&l, "periodic_up", "periodic", noParams) { (c: Ctx, _: [String: String]) -> Out in
            // de la o zi la săptămâna ei, de la o săptămână la luna ei, de la lună la trimestru, de la trimestru la an
            guard let (k, d) = Periodic.parse(c.path ?? "") else { return .fail("@m_not_periodic") }
            let up: PKind
            switch k {
            case .day: up = .week
            case .week: up = .month
            case .month: up = .quarter
            case .quarter: up = .year
            case .year: return .fail("@m_not_periodic")
            }
            return open(c, up, d)
        }
    }

    private static func addViews(_ l: inout [Cmd]) {
        glob(&l, "calendar", "calendar", { (_: Ctx) -> [Param] in [Param(key: "month", def: "this month")] }) { (c: Ctx, a: [String: String]) -> Out in
            guard let m = Periodic.month(a["month"] ?? "this month", c.today) else { return .fail("@m_bad_date") }
            return .show(Periodic.calendar(c.vault, m, c.today))
        }
        glob(&l, "on_this_day", "on_this_day", { (_: Ctx) -> [Param] in [Param(key: "when", def: "today")] }) { (c: Ctx, a: [String: String]) -> Out in
            guard let d = dateOf(c, a) else { return .fail("@m_bad_date") }
            return .show(Periodic.onThisDay(c.vault, d))
        }
        glob(&l, "heatmap", "heatmap", noParams) { (c: Ctx, _: [String: String]) -> Out in .show(Periodic.heatmap(c.vault, c.today)) }
        glob(&l, "journal_feed", "journal_feed", { (_: Ctx) -> [Param] in [Param(key: "days", def: "7")] }) { (c: Ctx, a: [String: String]) -> Out in
            .show(Periodic.feed(c.vault, TaskKit.toIntOrNull(TaskKit.trim(a["days"] ?? "7")) ?? 7))
        }
    }

    private static func addDateLink(_ l: inout [Cmd]) {
        note(&l, "date_link", "date_links", noParams) { (c: Ctx, _: [String: String]) -> Out in
            let ch = Array(c.text)
            let phrase = TaskKit.trim(KU.sub(ch, c.s, c.e))
            if phrase.isEmpty { return .fail("@m_bad_date") }
            let iso: String
            if DateX.parse(phrase) != nil { iso = phrase }
            else if let n = DateX.natural(phrase, c.today) { iso = n }
            else { return .fail("@m_bad_date") }
            let link = TaskKit.eq(iso, phrase) ? "[[" + iso + "]]" : "[[" + iso + "|" + phrase + "]]"
            return edited(KU.sub(ch, 0, c.s) + link + KU.sub(ch, c.e, ch.count), c.s + link.count, c.s + link.count)
        }
    }
}
