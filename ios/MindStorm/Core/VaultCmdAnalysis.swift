import Foundation

// Portul Swift al CmdAnalysis.kt: comenzile de analiză (sănătatea vault-ului, graf, note similare, statistici, obiective de scris).
// Comenzile se adaugă în aceeași ordine ca în Kotlin (add* pe grupe). Excepțiile Kotlin prinse de `Commands.run` (`take` cu număr negativ)
// devin `Out.fail(mesaj)`. Ajutoarele de mai jos sunt interne, ca să le poată folosi și VaultCmdAnalysis2.swift.

enum CmdAnalysis {
    static let noParams: (Ctx) -> [Param] = { _ in [] }
    static let yesNo: [String] = ["no", "yes"]

    /// Ca `Commands.run`: o excepție Kotlin devine `Fail(mesajul)`.
    static func guarded(_ needsNote: Bool, _ f: @escaping (Ctx, [String: String]) throws -> Out) -> (Ctx, [String: String]) -> Out {
        return { c, a in
            if needsNote && c.path == nil { return .fail("?") }
            do { return try f(c, a) }
            catch let e as KException { return .fail(e.message) }
            catch { return .fail("\(error)") }
        }
    }

    static func note(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) throws -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: true, params: params, run: guarded(true, run)))
    }

    static func glob(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) throws -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: false, params: params, run: guarded(false, run)))
    }

    static func arg(_ a: [String: String], _ k: String) -> String { KA.trim(a[k] ?? "") }

    /// `toIntOrNull()` din Kotlin: număr în intervalul Int32, altfel nil.
    static func intOrNil(_ s: String) -> Int? { Int32(s).map { Int($0) } }

    static func int(_ a: [String: String], _ k: String, _ d: Int) -> Int { intOrNil(arg(a, k)) ?? d }

    static func item(_ p: String, _ sub: String = "") -> RItem { RItem(text: Md.baseName(p), path: p, sub: sub) }

    static func pct(_ x: Double) -> String { String(KA.mathRound(x * 100)) + "%" }

    /// Rezultat de editare cu pozițiile limitate la text (pozițiile sunt în caractere Swift).
    static func edited(_ t: String, _ s: Int, _ e: Int) -> Out {
        let n = t.count
        return .edit(t, min(max(s, 0), n), min(max(e, 0), n))
    }

    static func selection(_ c: Ctx) -> String { KU.sub(Array(c.text), c.s, c.e) }

    static func rows(_ text: String, _ lang: String) -> [RItem] {
        let s = TextStats.of(text, lang)
        var l: [RItem] = []
        func add(_ k: String, _ v: String) { l.append(RItem(text: "@t_s_" + k, sub: v)) }
        add("words", "\(s.words)"); add("chars", "\(s.chars)"); add("chars_nospace", "\(s.charsNoSpace)")
        add("sentences", "\(s.sentences)"); add("paragraphs", "\(s.paragraphs)"); add("lines", "\(s.lines)")
        add("unique", "\(s.unique) (\(TextStats.pct(s.unique, s.words))%)")
        l.append(RItem(text: "@t_s_read_time", sub: "@t_min|\(TextStats.reading(s.words))"))
        l.append(RItem(text: "@t_s_speak_time", sub: "@t_min|\(TextStats.speaking(s.words))"))
        if s.sentences > 0 {
            add("avg_sentence", TextStats.f1(Double(s.words) / Double(s.sentences)))
            add("longest_sentence", "\(s.longest)")
        }
        if let f = TextStats.flesch(s) { add("flesch", TextStats.f1(f)) }
        if let g = TextStats.grade(s) { add("grade", TextStats.f1(g)) }
        return l
    }

    static func add(_ l: inout [Cmd]) {
        addHealth(&l)
        addGraph(&l)
        addSimilar(&l)
        addStats(&l)
        addGoals(&l)
    }

    // ---- sănătatea vault-ului ----

    private static func addHealth(_ l: inout [Cmd]) {
        glob(&l, "health_report", "health", noParams) { c, _ in .show(Health.report(c.vault)) }
        glob(&l, "act_create_note", "health", { _ in [Param(key: "name")] }) { c, a in
            let n = KU.trim(arg(a, "name"), ["/"])
            if n.isEmpty || KA.has(n, "..") { return .fail("@m_no_title") }
            let p = Names.path("", n)
            if c.vault.text(p) != nil { return .msg("@m_exists") }
            return .put(write: [(p, "# " + Md.baseName(p) + "\n")], msg: "@m_created|" + Md.baseName(p), then: Act(cmd: "health_report"))
        }
        glob(&l, "create_missing", "health", { _ in [Param(key: "folder")] }) { c, a in
            var w: [(String, String)] = []
            for t in c.vault.unresolved().keys.sorted(by: { KA.cmp($0, $1) < 0 }) {
                let name = KU.trim(t, ["/"])
                if KA.has(t, "..") || name.isEmpty { continue }
                let p = Names.path(arg(a, "folder"), name)
                if c.vault.text(p) == nil && !w.contains(where: { $0.0 == p }) { w.append((p, "# " + Md.baseName(p) + "\n")) }
            }
            if w.isEmpty { return .msg("@m_nothing_changed") }
            return .put(write: w, msg: "@m_created_n|\(w.count)")
        }
        glob(&l, "delete_empty", "health", { _ in [Param(key: "confirm", def: "no", choices: yesNo)] }) { c, a in
            if arg(a, "confirm") != "yes" { return .fail("@m_confirm") }
            let del = c.vault.paths.filter { p in Goals.words(c.vault.text(p) ?? "") == 0 && c.vault.backlinks(p).isEmpty }
            if del.isEmpty { return .msg("@m_nothing_changed") }
            return .put(delete: del, msg: "@m_deleted_n|\(del.count)")
        }
    }

    // ---- graf ----

    private static func graphReport(_ v: Vault) -> Out {
        let g = GraphX(v)
        if g.n == 0 { return .show(VReport(title: "@c_graph_report", blocks: [.h("@t_nothing_here")])) }
        let comps = g.components()
        let isolated = (0..<g.n).filter { g.adj[$0].isEmpty }.count
        let avg = 2.0 * Double(g.edges) / Double(g.n)
        let dens = g.n < 2 ? 0.0 : Double(g.edges) / (Double(g.n) * Double(g.n - 1))
        let rank = g.pageRank()
        func top(_ f: (Int) -> Double) -> [RItem] {
            let vals = (0..<g.n).map(f)
            let order = KA.sorted(Array(0..<g.n)) { a, b in
                let r = KU.cmpDouble(-vals[a], -vals[b])
                return r != 0 ? r : KA.cmp(g.nodes[a], g.nodes[b])
            }
            return order.prefix(10).filter { vals[$0] > 0 }.map { RItem(text: Md.baseName(g.nodes[$0]), path: g.nodes[$0], sub: TextStats.f1(vals[$0])) }
        }
        let density = KA.dstr(Double(KA.mathRound(dens * 10000)) / 100.0) + "%"
        let summary: [RItem] = [
            RItem(text: "@t_g_notes", sub: "\(g.n)"), RItem(text: "@t_g_links", sub: "\(g.edges)"), RItem(text: "@t_g_components", sub: "\(comps.count)"),
            RItem(text: "@t_g_largest", sub: "\(comps[0].count)"), RItem(text: "@t_g_isolated", sub: "\(isolated)"),
            RItem(text: "@t_g_avg_degree", sub: TextStats.f1(avg)), RItem(text: "@t_g_density", sub: density),
        ]
        let topIn = top { Double(g.inn[$0].count) }
        let topOut = top { Double(g.out[$0].count) }
        let topRank = top { rank[$0] * 1000 }
        let blocks: [RB] = [.l(summary), .h("@t_g_top_in"), .l(topIn), .h("@t_g_top_out"), .l(topOut), .h("@t_g_top_rank"), .l(topRank)]
        return .show(VReport(title: "@c_graph_report", blocks: blocks))
    }

    private static func graphHubs(_ c: Ctx, _ a: [String: String]) throws -> Out {
        let g = GraphX(c.vault)
        let rank = g.pageRank()
        let bc = g.betweenness()
        let all = KA.sorted(Array(0..<g.n)) { x, y in
            let r = KU.cmpDouble(-rank[x], -rank[y])
            return r != 0 ? r : KA.cmp(g.nodes[x], g.nodes[y])
        }
        let order = try KA.take(all, int(a, "top", 25))
        let rows: [[String]] = order.map { [Md.baseName(g.nodes[$0]), "\(g.inn[$0].count)", "\(g.out[$0].count)", TextStats.f1(rank[$0] * 1000), TextStats.f1(bc[$0])] }
        let paths: [String?] = order.map { g.nodes[$0] }
        let cols = ["@t_col_note", "@t_col_in", "@t_col_out", "@t_col_rank", "@t_col_between"]
        return .show(VReport(title: "@c_graph_hubs", blocks: [.t(cols: cols, rows: rows, paths: paths)]))
    }

    /// Mai multe legături întâi, apoi după nume.
    private static func byDegree(_ g: GraphX) -> (Int, Int) -> Int {
        return { x, y in g.adj[x].count != g.adj[y].count ? KA.ci(g.adj[y].count, g.adj[x].count) : KA.cmp(g.nodes[x], g.nodes[y]) }
    }

    private static func graphComponents(_ c: Ctx) -> Out {
        let g = GraphX(c.vault)
        var blocks: [RB] = []
        let comps = g.components()
        let lone = comps.filter { $0.count == 1 }
        for (k, comp) in comps.filter({ $0.count > 1 }).enumerated() {
            blocks.append(.h("@t_g_comp|\(k + 1)|\(comp.count)"))
            blocks.append(.l(KA.sorted(comp, byDegree(g)).prefix(40).map { item(g.nodes[$0], "\(g.adj[$0].count)") }))
        }
        if !lone.isEmpty {
            blocks.append(.h("@t_g_isolated_n|\(lone.count)"))
            blocks.append(.l(lone.prefix(60).map { item(g.nodes[$0[0]]) }))
        }
        if blocks.isEmpty { blocks.append(.h("@t_nothing_here")) }
        return .show(VReport(title: "@c_graph_components", blocks: blocks))
    }

    private static func graphPath(_ c: Ctx, _ a: [String: String]) -> Out {
        let pa = c.vault.resolve(arg(a, "from"), from: c.path)
        let pb = c.vault.resolve(arg(a, "to"), from: c.path)
        guard !arg(a, "from").isEmpty, !arg(a, "to").isEmpty, let x = pa, let y = pb else { return .fail("@m_no_target") }
        let g = GraphX(c.vault)
        // în Kotlin `index(..)!!` ar fi aruncat NullPointerException (prinsă de Commands.run)
        guard let ia = g.index(x), let ib = g.index(y) else { return .fail("java.lang.NullPointerException") }
        guard let r = g.path(ia, ib) else { return .msg("@m_no_path") }
        let steps: [RItem] = r.enumerated().map { item(g.nodes[$0.element], "\($0.offset)") }
        return .show(VReport(title: "@c_graph_path", blocks: [.h("@t_g_steps|\(r.count - 1)"), .l(steps)]))
    }

    private static func graphRelated(_ c: Ctx, _ a: [String: String]) throws -> Out {
        let g = GraphX(c.vault)
        guard let i = g.index(c.path ?? "") else { return .fail("@m_no_notes") }
        let s = try g.suggest(i, int(a, "top", 20))
        if s.isEmpty { return .show(VReport(title: "@c_graph_related", blocks: [.h("@t_nothing_here")])) }
        let rows: [[String]] = s.map { [Md.baseName(g.nodes[$0.to]), "\($0.common)", pct($0.jaccard), TextStats.f1($0.aa)] }
        let paths: [String?] = s.map { g.nodes[$0.to] }
        let cols = ["@t_col_note", "@t_col_common", "@t_col_jaccard", "@t_col_adamic"]
        return .show(VReport(title: "@c_graph_related", blocks: [.t(cols: cols, rows: rows, paths: paths)]))
    }

    private static func graphCommunities(_ c: Ctx) -> Out {
        let g = GraphX(c.vault)
        let lab = g.communities()
        var by: [Int: [Int]] = [:]
        for i in 0..<g.n { by[lab[i], default: []].append(i) }
        let groups = KA.sorted(by.values.filter { $0.count > 1 }) { x, y in x.count != y.count ? KA.ci(y.count, x.count) : KA.ci(x[0], y[0]) }
        var blocks: [RB] = []
        for (k, grp) in groups.enumerated() {
            blocks.append(.h("@t_g_comm|\(k + 1)|\(grp.count)"))
            blocks.append(.l(KA.sorted(grp, byDegree(g)).prefix(8).map { item(g.nodes[$0], "\(g.adj[$0].count)") }))
        }
        if blocks.isEmpty { blocks.append(.h("@t_nothing_here")) }
        return .show(VReport(title: "@c_graph_communities", blocks: blocks))
    }

    private static func graphDistance(_ c: Ctx, _ a: [String: String]) -> Out {
        let g = GraphX(c.vault)
        guard let i = g.index(c.path ?? "") else { return .fail("@m_no_notes") }
        let depth = min(max(int(a, "depth", 3), 1), 8)
        let d = g.bfs(i, depth)
        var blocks: [RB] = []
        for k in 1...depth {
            let at = KA.sorted((0..<g.n).filter { d[$0] == k }) { KA.cmp(g.nodes[$0], g.nodes[$1]) }
            if at.isEmpty { continue }
            blocks.append(.h("@t_g_dist|\(k)|\(at.count)"))
            blocks.append(.l(at.prefix(40).map { item(g.nodes[$0]) }))
        }
        if blocks.isEmpty { blocks.append(.h("@t_nothing_here")) }
        return .show(VReport(title: "@c_graph_distance", blocks: blocks))
    }

    private static func addGraph(_ l: inout [Cmd]) {
        glob(&l, "graph_report", "graph_stats", noParams) { c, _ in graphReport(c.vault) }
        glob(&l, "graph_hubs", "graph_stats", { _ in [Param(key: "top", def: "25")] }, graphHubs)
        glob(&l, "graph_components", "graph_stats", noParams) { c, _ in graphComponents(c) }
        glob(&l, "graph_path", "graph_stats", { _ in [Param(key: "from"), Param(key: "to")] }, graphPath)
        note(&l, "graph_related", "graph_stats", { _ in [Param(key: "top", def: "20")] }, graphRelated)
        glob(&l, "graph_communities", "graph_stats", noParams) { c, _ in graphCommunities(c) }
        note(&l, "graph_distance", "graph_stats", { _ in [Param(key: "depth", def: "3")] }, graphDistance)
    }
}
