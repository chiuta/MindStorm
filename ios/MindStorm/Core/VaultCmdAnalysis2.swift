import Foundation

// Portul Swift al CmdAnalysis.kt, partea a doua: note similare, statistici, obiective de scris (continuarea lui VaultCmdAnalysis.swift).

extension CmdAnalysis {
    // ---- note similare ----

    private static func similarList(_ title: String, _ s: [(String, Double)]) -> Out {
        let b: RB = s.isEmpty ? .h("@t_nothing_here") : .l(s.map { item($0.0, pct($0.1)) })
        return .show(VReport(title: title, blocks: [b]))
    }

    private static func similarLinks(_ c: Ctx, _ a: [String: String]) throws -> Out {
        let p = c.path ?? ""
        var linked = Set<String>()
        for b in c.vault.backlinks(p) { linked.insert(b.from) }
        for o in c.vault.outgoing(p) { if let t = c.vault.resolve(o.target, from: p) { linked.insert(t) } }
        let rest = try Similar(c.vault).similar(p, 100).filter { !linked.contains($0.0) }
        return similarList("@c_similar_links", try KA.take(rest, int(a, "top", 15)))
    }

    private static func keywords(_ c: Ctx, _ a: [String: String]) throws -> Out {
        let k = try Similar(c.vault).keywords(c.path ?? "", int(a, "top", 10))
        let b: RB = k.isEmpty ? .h("@t_nothing_here") : .l(k.map { RItem(text: $0.0, sub: TextStats.f1($0.1), act: Act(cmd: "tag_add_note", args: ["tag": $0.0])) })
        return .show(VReport(title: "@c_keywords", blocks: [b]))
    }

    private static func tagSuggest(_ c: Ctx) throws -> Out {
        let p = c.path ?? ""
        let sim = Similar(c.vault)
        let have = Set((c.vault.info(p)?.tags ?? []).map { KU.lower($0) })
        var score: [String: Double] = [:]
        for (q, s) in try sim.similar(p, 8) {
            for t in c.vault.info(q)?.tags ?? [] where !have.contains(KU.lower(t)) { score[t, default: 0.0] += s }
        }
        let sorted = KA.sorted(score.map { ($0.key, $0.value) }) { a, b in
            let r = KU.cmpDouble(-a.1, -b.1)
            return r != 0 ? r : KA.cmp(a.0, b.0)
        }
        let top = Array(sorted.prefix(10))
        let b: RB = top.isEmpty ? .h("@t_nothing_here") : .l(top.map { RItem(text: "#" + $0.0, sub: TextStats.f1($0.1), act: Act(cmd: "tag_add_note", args: ["tag": $0.0])) })
        return .show(VReport(title: "@c_tag_suggest", blocks: [b]))
    }

    private static func duplicatesSimilar(_ c: Ctx, _ a: [String: String]) -> Out {
        let raw = KU.toDouble(arg(a, "threshold")) ?? 0.85
        let th = raw < 0.1 ? 0.1 : (raw > 1.0 ? 1.0 : raw)
        let ps = Similar(c.vault).pairs(th)
        let b: RB = ps.isEmpty ? .h("@t_nothing_here") : .l(ps.prefix(60).map { RItem(text: Md.baseName($0.0) + " ≈ " + Md.baseName($0.1), path: $0.0, sub: pct($0.2)) })
        return .show(VReport(title: "@c_duplicates_similar", blocks: [b]))
    }

    private static func relatedInsert(_ c: Ctx, _ a: [String: String]) throws -> Out {
        let s = try Similar(c.vault).similar(c.path ?? "", int(a, "count", 5))
        if s.isEmpty { return .fail("@m_no_notes") }
        let h = arg(a, "heading")
        let links = s.map { "- [[" + AutoLink.target(c.vault, $0.0) + "]]" }.joined(separator: "\n")
        let nt = KA.trimEnd(c.text) + "\n\n" + "## " + (h.isEmpty ? "Related" : h) + "\n\n" + links + "\n"
        return edited(nt, nt.count, nt.count)
    }

    static func addSimilar(_ l: inout [Cmd]) {
        note(&l, "similar_notes", "similar", { _ in [Param(key: "top", def: "15")] }) { c, a in
            similarList("@c_similar_notes", try Similar(c.vault).similar(c.path ?? "", int(a, "top", 15)))
        }
        note(&l, "similar_links", "similar", { _ in [Param(key: "top", def: "15")] }, similarLinks)
        note(&l, "keywords", "similar", { _ in [Param(key: "top", def: "10")] }, keywords)
        note(&l, "tag_suggest", "similar", noParams) { c, _ in try tagSuggest(c) }
        glob(&l, "duplicates_similar", "similar", { _ in [Param(key: "threshold", def: "0.85")] }, duplicatesSimilar)
        note(&l, "related_insert", "similar", { _ in [Param(key: "count", def: "5"), Param(key: "heading", def: "Related")] }, relatedInsert)
    }

    // ---- statistici ----

    private static func noteStats(_ c: Ctx) -> Out {
        let p = c.path ?? ""
        var blocks: [RB] = []
        var mine = rows(Md.body(c.text), c.lang)
        if let info = c.vault.info(p) {
            mine.append(RItem(text: "@t_s_headings", sub: "\(info.headings.count)"))
            mine.append(RItem(text: "@t_s_links_out", sub: "\(info.links.count)"))
            mine.append(RItem(text: "@t_s_backlinks", sub: "\(c.vault.backlinks(p).count)"))
            mine.append(RItem(text: "@t_s_tags", sub: "\(info.tags.count)"))
            mine.append(RItem(text: "@t_s_tasks_open", sub: "\(info.tasks.filter { !$0.done }.count)"))
        }
        blocks.append(.l(mine))
        if c.s != c.e {
            blocks.append(.h("@t_s_selection"))
            blocks.append(.l(rows(selection(c), c.lang)))
        }
        return .show(VReport(title: "@c_note_stats", blocks: blocks))
    }

    static func addStats(_ l: inout [Cmd]) {
        glob(&l, "vault_stats", "stats", noParams) { c, _ in .show(VaultStats.report(c.vault)) }
        note(&l, "note_stats", "stats", noParams) { c, _ in noteStats(c) }
        glob(&l, "word_freq", "stats", { _ in [Param(key: "scope"), Param(key: "top", def: "30"), Param(key: "min", def: "4")] }) { c, a in
            var ps: [String]
            if KU.lower(arg(a, "scope")) == "this", let p = c.path { ps = [p] } else { ps = VQuery.scope(c.vault, arg(a, "scope")) }
            return .show(try VaultStats.frequency(c.vault, ps, int(a, "top", 30), int(a, "min", 4)))
        }
        note(&l, "count_selection", "stats", noParams) { c, _ in
            let s = TextStats.of(c.s != c.e ? selection(c) : Md.body(c.text), c.lang)
            return .msg("@m_counts|\(s.words)|\(s.chars)|\(TextStats.reading(s.words))")
        }
        glob(&l, "stats_timeline", "stats", noParams) { c, _ in .show(VaultStats.timeline(c.vault)) }
    }

    // ---- obiective de scris ----

    private static func goalSet(_ c: Ctx, _ a: [String: String]) -> Out {
        guard let w = intOrNil(arg(a, "words")), w >= 0 else { return .fail("@m_bad_number") }
        let nt = w == 0 ? Props.remove(c.text, "goal") : Props.set(c.text, "goal", String(w))
        if nt == c.text { return .msg("@m_nothing_changed") }
        let d = nt.count - c.text.count
        return edited(nt, c.s + d, c.e + d)
    }

    private static func goalsReport(_ c: Ctx) -> Out {
        var rowsL: [(String, Int, Int)] = []
        for p in c.vault.paths {
            guard let g = Goals.of(c.vault, p) else { continue }
            rowsL.append((p, Goals.words(c.vault.text(p) ?? ""), g))
        }
        if rowsL.isEmpty { return .show(VReport(title: "@c_goals_report", blocks: [.h("@t_no_goals")])) }
        let sorted = KA.sorted(rowsL) { a, b in
            let x = TextStats.pct(a.1, a.2), y = TextStats.pct(b.1, b.2)
            return x != y ? KA.ci(y, x) : KA.cmp(a.0, b.0)
        }
        let tw = rowsL.reduce(0) { $0 + $1.1 }
        let tg = rowsL.reduce(0) { $0 + $1.2 }
        let rows: [[String]] = sorted.map { [Md.baseName($0.0), "\($0.1)", "\($0.2)", "\(TextStats.pct($0.1, $0.2))%", TextStats.bar(min($0.1, $0.2), $0.2)] }
        let cols = ["@t_col_note", "@t_col_words", "@t_col_goal", "@t_col_pct", "@t_col_bar"]
        let paths: [String?] = sorted.map { $0.0 }
        return .show(VReport(title: "@c_goals_report", blocks: [.h("@t_goal_total|\(tw)|\(tg)|\(TextStats.pct(tw, tg))"), .t(cols: cols, rows: rows, paths: paths)]))
    }

    private static func goalProgress(_ c: Ctx) -> Out {
        var g: Int? = Goals.of(c.vault, c.path ?? "")
        if g == nil {
            let pr = Md.frontmatter(c.text).0
            if let x = pr["goal"] ?? pr["word-goal"], let d = KU.toDouble(KA.trim(KA.kstr(x))) { g = KA.toInt(d) }
        }
        guard let goal = g, goal > 0 else { return .fail("@m_no_goal") }
        let w = Goals.words(c.text)
        return .msg("@m_goal|\(w)|\(goal)|\(TextStats.pct(w, goal))")
    }

    static func addGoals(_ l: inout [Cmd]) {
        note(&l, "goal_set", "goals", { c in [Param(key: "words", def: String(Goals.of(c.vault, c.path ?? "") ?? 500))] }) { c, a in goalSet(c, a) }
        glob(&l, "goals_report", "goals", noParams) { c, _ in goalsReport(c) }
        note(&l, "goal_progress", "goals", noParams) { c, _ in goalProgress(c) }
    }
}
