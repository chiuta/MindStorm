import Foundation

// Portul Swift al CmdLearn.kt: cartonașe cu repetiție spațiată — crearea, sesiunea de învățat (prin rapoarte), statistici.

private func jrx(_ p: String) -> TaskKit.Rx { TaskKit.Rx(TaskKit.icu(p)) }

enum CmdLearn {
    private static let YESNO: [String] = ["no", "yes"]
    private static let noParams: (Ctx) -> [Param] = { _ in [] }
    private static let clozeRe = jrx(#"\{\{c(\d+)::"#)

    private static func note(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: true, params: params, run: run))
    }

    private static func glob(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: false, params: params, run: run))
    }

    private static func arg(_ a: [String: String], _ k: String) -> String { TaskKit.trim(a[k] ?? "") }

    private static func limit(_ a: [String: String]) -> Int { min(1000, max(0, TaskKit.toIntOrNull(arg(a, "newcards")) ?? 20)) }

    /// `indexOf('\n', from)` sau lungimea textului.
    private static func eolFrom(_ chars: [Character], _ from: Int) -> Int {
        var i = max(0, from)
        while i < chars.count {
            if chars[i] == "\n" { return i }
            i += 1
        }
        return chars.count
    }

    /// `lastIndexOf('\n', from)`.
    private static func lastNl(_ chars: [Character], _ from: Int) -> Int {
        var i = min(from, chars.count - 1)
        while i >= 0 {
            if chars[i] == "\n" { return i }
            i -= 1
        }
        return -1
    }

    /// Adaugă eticheta `flashcards` dacă nota nu are una; poziția se mută cu cât a crescut textul.
    private static func withTag(_ t0: String, _ pos0: Int) -> (String, Int) {
        if Srs.tagged(t0) { return (t0, pos0) }
        let t = Props.addItem(t0, "tags", "flashcards")
        return (t, pos0 + (t.count - t0.count))
    }

    static func add(_ l: inout [Cmd]) {
        addCreate(&l)
        addSession(&l)
        addActs(&l)
    }

    private static func addCreate(_ l: inout [Cmd]) {
        note(&l, "srs_new", "srs_new", { (_: Ctx) -> [Param] in
            [Param(key: "question"), Param(key: "answer"), Param(key: "reverse", def: "no", choices: YESNO)]
        }) { (c: Ctx, a: [String: String]) -> Out in
            let q = arg(a, "question")
            let ans = arg(a, "answer")
            if q.isEmpty || ans.isEmpty { return .fail("@m_no_find") }
            let card = KU.lit(q, "\n", " ") + (arg(a, "reverse") == "yes" ? ":::" : "::") + KU.lit(ans, "\n", " ")
            // linia nouă vine după linia cursorului
            let chars = Array(c.text)
            let eol = eolFrom(chars, c.e)
            let t0 = KU.sub(chars, 0, eol) + "\n" + card + KU.sub(chars, eol, chars.count)
            let (t, pos) = withTag(t0, eol + 1 + card.count)
            return .edit(t, pos, pos)
        }

        note(&l, "srs_cloze", "srs_new", noParams) { (c: Ctx, _: [String: String]) -> Out in
            if c.s == c.e { return .fail("@m_no_selection") }
            let chars = Array(c.text)
            let ls = lastNl(chars, c.s - 1) + 1
            let le = eolFrom(chars, c.e)
            var top = 0
            for h in clozeRe.findAll(KU.sub(chars, ls, le)) {
                let v = TaskKit.toIntOrNull(h.g[1]) ?? Int(Int32.max)
                if v > top { top = v }
            }
            let ins = "{{c\(top + 1)::" + KU.sub(chars, c.s, c.e) + "}}"
            let t0 = KU.sub(chars, 0, c.s) + ins + KU.sub(chars, c.e, chars.count)
            let (t, pos) = withTag(t0, c.s + ins.count)
            return .edit(t, pos, pos)
        }
    }

    private static func addSession(_ l: inout [Cmd]) {
        note(&l, "srs_cards", "srs_cards", noParams) { (c: Ctx, _: [String: String]) -> Out in
            .show(Srs.noteReport(c.vault, c.path ?? "", c.today))
        }

        glob(&l, "srs_review", "srs_review", { (c: Ctx) -> [Param] in
            [Param(key: "deck", def: "", choices: [""] + Srs.decks(c.vault)), Param(key: "newcards", def: "20")]
        }) { (c: Ctx, a: [String: String]) -> Out in
            .show(Srs.review(c.vault, arg(a, "deck"), limit(a), c.today))
        }

        glob(&l, "srs_stats", "srs_stats", noParams) { (c: Ctx, _: [String: String]) -> Out in .show(Srs.stats(c.vault, c.today)) }

        note(&l, "srs_reset", "srs_reset", { (_: Ctx) -> [Param] in [Param(key: "confirm", def: "no", choices: YESNO)] }) { (c: Ctx, a: [String: String]) -> Out in
            if arg(a, "confirm") != "yes" { return .fail("@m_confirm") }
            let t = Srs.resetAll(c.text)
            if TaskKit.eq(t, c.text) { return .fail("@m_nothing_changed") }
            return .edit(t, min(c.s, t.count), min(c.e, t.count))
        }
    }

    /// Acțiunile din sesiunea de învățat (ascunse din liste).
    private static func addActs(_ l: inout [Cmd]) {
        l.append(Cmd(id: "act_srs_show", opt: "srs_review", needsNote: false, params: noParams, run: { (c: Ctx, a: [String: String]) -> Out in
            guard let card = Srs.find(c.vault, arg(a, "path"), TaskKit.toIntOrNull(arg(a, "line")) ?? -1, TaskKit.toIntOrNull(arg(a, "idx")) ?? 0, arg(a, "h")) else {
                return .fail("@m_task_moved")
            }
            return .show(Srs.answer(card, arg(a, "deck"), limit(a), c.today))
        }))
        l.append(Cmd(id: "act_srs_grade", opt: "srs_review", needsNote: false, params: noParams, run: { (c: Ctx, a: [String: String]) -> Out in
            let path = arg(a, "path")
            guard let card = Srs.find(c.vault, path, TaskKit.toIntOrNull(arg(a, "line")) ?? -1, TaskKit.toIntOrNull(arg(a, "idx")) ?? 0, arg(a, "h")) else {
                return .fail("@m_task_moved")
            }
            let g = min(3, max(0, TaskKit.toIntOrNull(arg(a, "grade")) ?? 2))
            let txt = c.vault.text(path) ?? ""
            let count = Srs.parse(path, txt, card.deck).filter { (f: Flash) -> Bool in f.line == card.line }.count
            let t = Srs.setSched(txt, card, count, Srs.next(card.sched, g, c.today))
            return .put(write: [(path, t)], then: Act(cmd: "srs_review", args: ["deck": arg(a, "deck"), "newcards": String(limit(a))]))
        }))
    }
}
