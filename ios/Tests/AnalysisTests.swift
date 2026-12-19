import XCTest
@testable import MindStorm

/// Oglinda testelor `health`, `graphAnalysis`, `similar`, `stats`, `goals` și a asertărilor de analiză din `registry` (OpsTest.kt).
/// Comenzile de analiză nu sunt încă în `Commands.all`: se rulează dintr-o listă locală, cu aceleași verificări ca `Commands.run`.
/// Testele `similar`, `stats`, `goals`, `registry` sunt în AnalysisTestsText.swift (aceeași clasă, extensie).
final class AnalysisTests: XCTestCase {
    let today = "2026-12-19"

    static let cmds: [Cmd] = {
        var l: [Cmd] = []
        CmdAnalysis.add(&l)
        return l
    }()

    func ctx(_ v: Vault, _ path: String?, _ text: String?, _ s: Int, _ e: Int?) -> Ctx {
        Ctx(vault: v, path: path, text: text ?? (path.flatMap { v.text($0) } ?? ""), s: s, e: e ?? s, today: today, time: "10:30", lang: "en", opts: Options())
    }

    /// Ca `Commands.run` din Kotlin, pe lista locală de comenzi de analiză.
    func run(_ v: Vault, _ id: String, _ args: [String: String] = [:], path: String? = nil, text: String? = nil, s: Int = 0, e: Int? = nil) -> Out {
        guard let c = AnalysisTests.cmds.first(where: { $0.id == id }) else { return .fail("?") }
        let cx = ctx(v, path, text, s, e)
        if c.needsNote && cx.path == nil { return .fail("?") }
        if c.needsNote && (cx.s < 0 || cx.e < cx.s || cx.e > cx.text.count) { return .fail("?") }
        return c.run(cx, args)
    }

    /// Aplică un rezultat de tip Put ca VaultRepo: redenumiri, scrieri, ștergeri.
    func apply(_ v: Vault, _ o: Out) {
        guard case .put(let write, let delete, let rename, _, _, _) = o else { return XCTFail("expected Put, got \(o)") }
        for (a, b) in rename { v.rename(a, b) }
        for (p, t) in write { v.put(p, t) }
        for p in delete { v.remove(p) }
    }

    func isFail(_ o: Out) -> Bool { if case .fail = o { return true }; return false }
    func isMsg(_ o: Out) -> Bool { if case .msg = o { return true }; return false }
    func isL(_ b: RB) -> Bool { if case .l = b { return true }; return false }
    func isT(_ b: RB) -> Bool { if case .t = b { return true }; return false }

    func msg(_ o: Out) -> String {
        if case .msg(let t) = o { return t }
        XCTFail("expected Msg, got \(o)")
        return ""
    }

    func edit(_ o: Out) -> String {
        if case .edit(let t, _, _) = o { return t }
        XCTFail("expected Edit, got \(o)")
        return ""
    }

    func report(_ o: Out) -> VReport {
        if case .show(let r) = o { return r }
        XCTFail("expected Show, got \(o)")
        return VReport(title: "", blocks: [])
    }

    func hText(_ b: RB) -> String {
        if case .h(let t) = b { return t }
        XCTFail("expected H")
        return ""
    }

    func lItems(_ b: RB) -> [RItem] {
        if case .l(let i) = b { return i }
        XCTFail("expected L")
        return []
    }

    func tRows(_ b: RB) -> [[String]] {
        if case .t(_, let r, _) = b { return r }
        XCTFail("expected T")
        return []
    }

    func texts(_ r: VReport) -> [String] {
        r.blocks.flatMap { b -> [String] in
            switch b {
            case .h(let t): return [t]
            case .l(let items): return items.flatMap { [$0.text, $0.sub] }
            case .t(let cols, let rows, _): return rows.flatMap { $0 } + cols
            default: return []
            }
        }
    }

    func testHealth() {
        let v = Vault()
        v.put("A.md", "# A\nlinks [[Missing]] and [[B#No heading]] and [[B]]\n")
        v.put("B.md", "# B\n\n## Real\ntext\n"); v.put("Orphan.md", "alone alone alone alone alone alone\n"); v.put("Empty.md", "\n")
        v.put("D1.md", "same words in this note here"); v.put("Sub/D1.md", "same words in this note here")
        let r = report(run(v, "health_report"))
        let all = texts(r)
        XCTAssertTrue(all.contains { $0 == "Missing" })
        XCTAssertTrue(all.contains { $0.contains("No heading") })
        XCTAssertTrue(all.contains { $0 == "Orphan" })
        XCTAssertTrue(all.contains { $0 == "Empty" })
        XCTAssertTrue(all.contains { $0.contains("D1 = D1") })
        XCTAssertEqual(hText(r.blocks[0]), "@t_h_missing|1")
        let item = lItems(r.blocks[1])[0]
        let c = run(v, "act_create_note", item.act?.args ?? [:])
        guard case .put(_, _, _, _, _, let then) = c else { return XCTFail("expected Put, got \(c)") }
        XCTAssertEqual(then?.cmd, "health_report")
        apply(v, c)
        XCTAssertEqual(v.text("Missing.md"), "# Missing\n")
        v.put("X.md", "[[Nowhere]] and [[Also/Nowhere2]]\n")
        apply(v, run(v, "create_missing", ["folder": "New"]))
        XCTAssertNotNil(v.text("New/Nowhere.md")); XCTAssertNotNil(v.text("New/Also/Nowhere2.md"))
        XCTAssertTrue(isFail(run(v, "delete_empty")))
        apply(v, run(v, "delete_empty", ["confirm": "yes"]))
        XCTAssertNil(v.text("Empty.md"))
        XCTAssertTrue(isMsg(run(v, "delete_empty", ["confirm": "yes"])))
        let ok = Vault()
        ok.put("A.md", "# A\n#t [[B]]\n"); ok.put("B.md", "# B\n#t [[A]]\n")
        XCTAssertEqual(hText(report(run(ok, "health_report")).blocks[0]), "@t_h_ok")
    }

    func graphVault() -> Vault {
        let v = Vault()
        v.put("Hub.md", "[[A]] [[B]] [[C]] [[D]]\n")
        v.put("A.md", "[[Hub]] [[B]]\n"); v.put("B.md", "[[Hub]]\n"); v.put("C.md", "x\n"); v.put("D.md", "[[E]]\n"); v.put("E.md", "[[F]]\n"); v.put("F.md", "end\n")
        v.put("Lone.md", "alone\n"); v.put("Pair1.md", "[[Pair2]]\n"); v.put("Pair2.md", "p\n")
        return v
    }

    func testGraphAnalysis() throws {
        let v = graphVault()
        let g = GraphX(v)
        func ix(_ p: String) -> Int { g.index(p) ?? -1 }
        XCTAssertEqual(g.n, 10)
        XCTAssertEqual(g.edges, 10)
        let comps = g.components()
        XCTAssertEqual(comps.count, 3)
        XCTAssertEqual(comps[0].count, 7)
        XCTAssertEqual(comps[2].map { g.nodes[$0] }, ["Lone.md"])
        let rank = g.pageRank()
        XCTAssertEqual(rank.reduce(0, +), 1.0, accuracy: 1e-9)
        XCTAssertTrue(rank[ix("Hub.md")] > rank[ix("C.md")] || rank[ix("B.md")] > rank[ix("Lone.md")])
        let p = try XCTUnwrap(g.path(ix("A.md"), ix("F.md")))
        XCTAssertEqual(p.map { g.nodes[$0] }, ["A.md", "Hub.md", "D.md", "E.md", "F.md"])
        XCTAssertNil(g.path(ix("A.md"), ix("Lone.md")))
        let d = g.bfs(ix("Hub.md"))
        XCTAssertEqual(d[ix("F.md")], 3)
        XCTAssertEqual(d[ix("Lone.md")], -1)
        let bc = g.betweenness()
        XCTAssertTrue(bc[ix("Hub.md")] > bc[ix("A.md")])
        let lab = g.communities()
        XCTAssertEqual(lab[ix("Pair1.md")], lab[ix("Pair2.md")])
        XCTAssertTrue(lab[ix("Pair1.md")] != lab[ix("Hub.md")])
        let sug = try g.suggest(ix("B.md"), 5).map { g.nodes[$0.to] }
        XCTAssertTrue(sug.contains("C.md") || sug.contains("D.md"))
        XCTAssertFalse(sug.contains("A.md"))

        let rep = report(run(v, "graph_report"))
        XCTAssertEqual(lItems(rep.blocks[0])[0].sub, "10")
        let hubs = report(run(v, "graph_hubs", ["top": "3"]))
        XCTAssertEqual(tRows(hubs.blocks[0])[0][0], "Hub")
        let comp = report(run(v, "graph_components"))
        XCTAssertEqual(hText(comp.blocks[0]), "@t_g_comp|1|7")
        let path = report(run(v, "graph_path", ["from": "A", "to": "F"]))
        XCTAssertEqual(hText(path.blocks[0]), "@t_g_steps|4")
        XCTAssertTrue(isMsg(run(v, "graph_path", ["from": "A", "to": "Lone"])))
        XCTAssertTrue(isFail(run(v, "graph_path", ["from": "A", "to": "Zzz"])))
        let rel = report(run(v, "graph_related", path: "B.md"))
        XCTAssertTrue(isT(rel.blocks[0]))
        let comm = report(run(v, "graph_communities"))
        XCTAssertFalse(comm.blocks.isEmpty)
        let dist = report(run(v, "graph_distance", ["depth": "2"], path: "Hub.md"))
        XCTAssertEqual(hText(dist.blocks[0]), "@t_g_dist|1|4")
        XCTAssertEqual(hText(dist.blocks[2]), "@t_g_dist|2|1")
    }
}
