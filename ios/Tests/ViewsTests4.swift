import XCTest
@testable import MindStorm

/// ViewsTest.kt: kanban, tipuri de note, calcul în text, registrul de comenzi (+ ordinea comenzilor CmdViews din CmdViews.kt).
extension ViewsTests {
    func testKanbanCommands() throws {
        let v = vault()
        let n = run(v, "kanban_new", ["name": "Plan", "columns": "To do, Doing, Done"])
        XCTAssertEqual(put(n)?.open, "Plan.md")
        apply(v, n)
        XCTAssertTrue(v.text("Plan.md")!.contains("kanban-plugin"))
        XCTAssertTrue(isMsg(run(v, "kanban_new", ["name": "Plan"])))
        var t = edit(run(v, "kanban_add_card", ["column": "doing", "card": "Write tests"], path: "Plan.md")).text
        t = edit(run(v, "kanban_add_card", ["column": "Done", "card": "Ship"], path: "Plan.md", text: t)).text
        v.put("Plan.md", t)
        let cols = Kanban.parse(t)
        XCTAssertEqual(cols[1].cards, ["Write tests"]); XCTAssertEqual(cols[2].cards, ["Ship"])
        t = edit(run(v, "kanban_add_column", ["name": "Later"], path: "Plan.md")).text
        XCTAssertEqual(Kanban.parse(t).count, 4)
        XCTAssertTrue(isMsg(run(v, "kanban_add_column", ["name": "later"], path: "Plan.md", text: t)))
        v.put("Plan.md", t)
        // vedere cu mutare prin atingere
        let rep = report(run(v, "kanban_view", path: "Plan.md"))
        let card = boards(rep)[0][1].1[0]
        XCTAssertEqual(card.text, "Write tests")
        let mv = run(v, card.act!.cmd, card.act!.args)
        XCTAssertNotNil(put(mv))
        apply(v, mv)
        XCTAssertEqual(Kanban.parse(v.text("Plan.md")!)[2].cards.filter { $0 == "Write tests" }, ["Write tests"])
        XCTAssertEqual(put(mv)?.then?.cmd, "act_kanban_show")
        // arhivare
        apply(v, run(v, "kanban_archive", ["column": "Done"], path: "Plan.md"))
        XCTAssertTrue(v.text("Plan archive.md")!.contains("- [x] Ship (2026-12-19)"))
        XCTAssertTrue(Kanban.parse(v.text("Plan.md")!)[2].cards.isEmpty)
        XCTAssertTrue(isFail(run(v, "kanban_view", path: "Acme.md")))
    }

    func testTypes() throws {
        let v = vault()
        apply(v, run(v, "type_new", ["name": "Project", "fields": "status=todo, due, cost=0"]))
        let tp = v.info("Types/Project.md")!.props
        XCTAssertEqual(tp["status"], PV.s("todo")); XCTAssertEqual(tp["due"], PV.s("")); XCTAssertEqual(tp["cost"], PV.n(0))
        XCTAssertTrue(isMsg(run(v, "type_new", ["name": "project"])))
        v.put("Notes/N.md", "# N\n")
        let ap = edit(run(v, "type_apply", ["type": "Project"], path: "Notes/N.md"))
        v.put("Notes/N.md", ap.text)
        let props = v.info("Notes/N.md")!.props
        XCTAssertEqual(props["tags"], PV.l([PV.s("project")])); XCTAssertEqual(props["status"], PV.s("todo")); XCTAssertEqual(props["cost"], PV.n(0))
        XCTAssertNotNil(props["due"])
        XCTAssertTrue(isMsg(run(v, "type_apply", ["type": "Project"], path: "Notes/N.md")))
        XCTAssertTrue(isFail(run(v, "type_apply", ["type": "Nope"], path: "Notes/N.md")))
        // verificare și reparare
        v.put("Projects/Delta.md", "---\ntags: [project]\nstatus: todo\n---\n")
        let its = lists(report(run(v, "type_check"))).flatMap { $0 }
        XCTAssertEqual(its.map { $0.text }, ["Delta"]); XCTAssertEqual(its[0].sub, "due, cost")
        XCTAssertTrue(isFail(run(v, "type_fix")))
        apply(v, run(v, "type_fix", ["confirm": "yes"]))
        let d = v.info("Projects/Delta.md")!.props
        XCTAssertEqual(d["cost"], PV.n(0)); XCTAssertEqual(d["due"], PV.s(""))
        let ok = lists(report(run(v, "type_check"))).flatMap { $0 }.map { $0.text }
        XCTAssertEqual(ok, ["@t_h_ok"])
    }

    func testCalcCommands() throws {
        let v = vault()
        guard case .msg(let m) = run(v, "calc", ["expr": "cost * 2 + 1"], path: "Projects/Alpha.md") else { return XCTFail("expected Msg") }
        XCTAssertEqual(m, "201")
        guard case .msg(let m2) = run(v, "calc", ["expr": "nothing"]) else { return XCTFail("expected Msg") }
        XCTAssertEqual(m2, "∅")
        XCTAssertTrue(isFail(run(v, "calc", ["expr": "1 +"])))
        XCTAssertTrue(isFail(run(v, "calc", ["expr": ""])))
        let e = edit(run(v, "calc_insert", ["expr": "2 + 2"], path: "Acme.md", text: "x = 2 + 2 ok", s: 4, e: 9))
        XCTAssertEqual(e.text, "x = 4 ok"); XCTAssertEqual(e.s, 5)
        // selecția e expresia implicită
        let cmd = try XCTUnwrap(Commands.find("calc_insert"))
        XCTAssertEqual(cmd.params(ctx(vault(), "Acme.md", "x = 2 + 2 ok", 4, 9))[0].def, "2 + 2")
        XCTAssertTrue(heads(report(run(v, "formula_help"))).count >= 8)
    }

    func testRegistry() throws {
        let ids = Commands.all.map { $0.id }
        XCTAssertEqual(ids.count, Set(ids).count)
        for g in Opts.all where g.group == "views" { XCTAssertTrue(Commands.all.contains { $0.opt == g.id }, "no command for \(g.id)") }
        for c in Commands.all { XCTAssertNotNil(Opts.byId[c.opt], "option of \(c.id)") }
        var offMap: [String: Bool] = [:]
        for o in Opts.all where o.group == "views" { offMap[o.id] = false }
        let others: Set<String> = ["formulas", "relations", "query", "inline_fields", "kanban_cmds", "types"]
        XCTAssertTrue(Commands.available(Options(offMap), hasNote: true).allSatisfy { !$0.opt.hasPrefix("view_") && !others.contains($0.opt) })
        XCTAssertTrue(Commands.available(Options(), hasNote: true).allSatisfy { !$0.id.hasPrefix("act_") })
        XCTAssertTrue(Commands.available(Options(), hasNote: false).allSatisfy { !$0.needsNote })
        XCTAssertEqual(Opts.all.filter { $0.group == "views" }.count, 15)
        // fiecare comandă din vederi are parametri fără cheie dublă
        for c in Commands.all {
            let ks = c.params(ctx(vault(), "Acme.md")).map { $0.key }
            XCTAssertEqual(ks.count, Set(ks).count, c.id)
        }
    }

    /// Schimbările aduse bazei (Md.parseProps/wikiOnly, Parsed.tagOrder, Vault.words) și rotunjirile Java, verificate față de Kotlin.
    func testKotlinAlignments() throws {
        let v = Vault()
        v.put("w.md", "---\nl1: [[a]], [[b]]\nl2: [[a]]\nl3: [[a]] text\nl5: [[a]][[b]]\nl8: [ [[a]] ]\nl9: [[a|x]], [[b#h]]\nl11: [[]]\n---\n")
        let p = try XCTUnwrap(v.info("w.md")).props
        XCTAssertEqual(p["l1"], PV.l([.s("[[a]]"), .s("[[b]]")]))
        XCTAssertEqual(p["l2"], PV.s("[[a]]"))
        XCTAssertEqual(p["l3"], PV.s("[[a]] text"))
        XCTAssertEqual(p["l5"], PV.l([.s("[[a]]"), .s("[[b]]")]))
        XCTAssertEqual(p["l8"], PV.l([.s("[[a]]")]))
        XCTAssertEqual(p["l9"], PV.l([.s("[[a|x]]"), .s("[[b#h]]")]))
        XCTAssertEqual(p["l11"], PV.l([.s("[]")]))
        // Query.field("file.tags") păstrează ordinea inserării (întâi din text, apoi din proprietăți); Fields.get("file.tags") le sortează
        v.put("t.md", "---\ntags: [zeta, alpha]\n---\n#beta and #gamma/ and #alpha///\n")
        XCTAssertEqual(VQuery.field(v, "t.md", "file.tags"), PV.l(["beta", "gamma", "alpha", "zeta"].map { PV.s($0) }))
        XCTAssertEqual(Fields.get(v, "t.md", "file.tags"), L("alpha", "beta", "gamma", "zeta"))
        // words: separatorii sunt spațiile ASCII; un cuvânt format doar din spații Unicode nu se numără
        v.put("n.md", "a\u{a0}b c\u{2003}d e\u{3000}f  g\u{200b}h \u{a0} i\n")
        XCTAssertEqual(v.words("n.md"), 5)
        // regexReplace cu grup numit; -0.0 față de 0.0 ca în Math.max/Math.min
        XCTAssertEqual(try f("regexReplace(\"abc\", \"(?<x>b)\", \"${x}!\")"), .s("ab!c"))
        XCTAssertThrowsError(try f("regexReplace(\"abc\", \"(?<x>b)\", \"${y}\")")) { XCTAssertTrue($0 is FormulaError) }
        guard case .n(let mx) = try f("max(0 * -1, 0)"), case .n(let mn) = try f("min(0, 0 * -1)") else { return XCTFail("not numbers") }
        XCTAssertEqual(mx.sign, .plus); XCTAssertEqual(mn.sign, .minus)
    }

    /// Id-urile comenzilor CmdViews, în ordinea din CmdViews.kt (extrase din fișier: `view_$type` după `viewKeys`), imediat după cele din CmdAnalysis.
    static let viewsOrder = [
        "view_table", "view_list", "view_board", "view_calendar", "view_gallery", "view_timeline", "view_chart", "view_pivot",
        "act_set_prop", "act_view_day",
        "view_run", "views_saved", "view_delete", "view_snapshot", "view_refresh", "view_refresh_all",
        "calc", "calc_insert", "formula_help",
        "relations_report", "relation_add", "relation_remove", "relation_two_way",
        "query_run", "query_insert",
        "fields_report", "fields_to_props", "fields_add",
        "kanban_new", "kanban_add_card", "kanban_add_column", "kanban_archive", "kanban_view", "act_kanban_show", "act_kanban_move",
        "type_new", "type_apply", "type_check", "type_fix",
    ]

    func testViewsCommandOrder() throws {
        let ids = Commands.all.map { $0.id }
        let want = ViewsTests.viewsOrder
        let i = try XCTUnwrap(ids.firstIndex(of: "view_table"))
        XCTAssertTrue(i + want.count <= ids.count)
        XCTAssertEqual(Array(ids[i..<min(i + want.count, ids.count)]), want)
        var analysis: [Cmd] = []
        CmdAnalysis.add(&analysis)
        XCTAssertEqual(ids[i - 1], analysis.last?.id)
        // aceeași listă, extrasă din CmdViews.kt când fișierul există lângă sursele de test
        let kt = "/home/claude/MINDSTORM/app/src/main/java/tf/trom/mindstorm/core/vault/CmdViews.kt"
        guard let src = try? String(contentsOfFile: kt, encoding: .utf8) else { return }
        let types = TaskKit.Rx("\"([a-z]+)\" to listOf\\(\"scope\"").findAll(src).map { $0.g[1] }
        var order: [String] = []
        for h in TaskKit.Rx("(?m)^\\s+(?:glob|note)\\(l, \"([a-z_$]+)\"").findAll(src) {
            if h.g[1] == "view_$type" { order += types.map { "view_" + $0 } } else { order.append(h.g[1]) }
        }
        XCTAssertEqual(order, want)
    }
}
