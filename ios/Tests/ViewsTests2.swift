import XCTest
@testable import MindStorm

/// ViewsTest.kt, secțiunea „vederi”: tabel, listă/galerie, tablă, calendar, cronologie, grafic, pivot, interogare, formule greșite în vederi.
extension ViewsTests {
    func testTableView() throws {
        let v = vault()
        let r = report(run(v, "view_table", with(["cols": "status, cost, Double = cost * 2", "sort": "-cost"])))
        let t = table(r)
        XCTAssertEqual(t.cols, ["@t_col_note", "status", "cost", "Double"])
        XCTAssertEqual(t.rows.map { $0[0] }, ["Beta", "Alpha", "Gamma"])
        XCTAssertEqual(t.rows[0], ["Beta", "todo", "250", "500"])
        XCTAssertEqual(t.rows[2][3], "101")
        XCTAssertEqual(t.paths.map { $0 ?? "" }, ["Projects/Beta.md", "Projects/Alpha.md", "Projects/Gamma.md"])
        // filtru, limită, sortare după text
        let f1 = table(report(run(v, "view_table", with(["cols": "cost", "filter": "cost > 60", "sort": "file.name desc"]))))
        XCTAssertEqual(f1.rows.map { $0[0] }, ["Beta", "Alpha"])
        XCTAssertEqual(table(report(run(v, "view_table", with(["limit": "1", "sort": "cost"])))).rows.map { $0[0] }, ["Gamma"])
        XCTAssertEqual(table(report(run(v, "view_table", with(["limit": "1"])))).rows.count, 1)
        // coloană cu nume explicit file.name nu dublează numele
        XCTAssertEqual(table(report(run(v, "view_table", with(["cols": "file.name, status"])))).cols, ["file.name", "status"])
        // formulă fără etichetă
        XCTAssertEqual(table(report(run(v, "view_table", with(["cols": "=cost / 10"])))).cols, ["@t_col_note", "cost / 10"])
        // câmp din text
        XCTAssertEqual(table(report(run(v, "view_table", ["scope": "Projects", "cols": "rating", "filter": "rating > 0"]))).rows[0][1], "4")
    }

    func testTableGroupAndSummary() throws {
        let v = vault()
        let r = report(run(v, "view_table", with(["cols": "cost", "group": "status", "order": "todo, doing", "summary": "sum"])))
        XCTAssertEqual(heads(r), ["@t_group_head|todo|1", "@t_group_head|doing|1", "@t_group_head|done|1"])
        let sum = lists(r).last!
        XCTAssertEqual(sum.count, 1)
        XCTAssertEqual(sum[0].text, "cost"); XCTAssertEqual(sum[0].sub, "@t_op_sum|400.5")
        let avg = lists(report(run(v, "view_table", with(["cols": "cost, status", "summary": "avg"])))).last!
        XCTAssertEqual(avg.count, 1) // status nu e numeric
        let cnt = lists(report(run(v, "view_table", with(["cols": "cost, status", "summary": "count"])))).last!
        XCTAssertEqual(cnt.count, 2)
        // grupare după listă: nota apare în fiecare grup
        let v2 = Vault()
        v2.put("A.md", "---\ntags: [x, y]\n---\n"); v2.put("B.md", "---\ntags: [x]\n---\n")
        XCTAssertEqual(heads(report(run(v2, "view_list", ["group": "tags"]))), ["@t_group_head|x|2", "@t_group_head|y|1"])
        // grup gol
        XCTAssertEqual(heads(report(run(v, "view_list", ["scope": "Tasks", "group": "nothing"]))), ["@t_group_head|@t_none|2"])
        // nicio notă
        let e = report(run(v, "view_table", ["scope": "#nothing"]))
        XCTAssertEqual(items(e.blocks[0])[0].text, "@m_no_notes")
    }

    func testListAndGallery() throws {
        let v = vault()
        let l = items(report(run(v, "view_list", with(["cols": "status, Days = due - today()", "sort": "due"]))).blocks[0])
        XCTAssertEqual(l.map { $0.text }, ["Beta", "Alpha", "Gamma"])
        XCTAssertEqual(l[0].sub, "todo · Days: 0")
        XCTAssertEqual(l[0].path, "Projects/Beta.md")
        let g = items(report(run(v, "view_gallery", with(["sort": "file.name"]))).blocks[0])
        XCTAssertEqual(g[0].sub, "First paragraph of alpha.")
    }

    func testBoardView() throws {
        let v = vault()
        let r = report(run(v, "view_board", with(["group": "status", "order": "todo, doing, done", "cols": "cost"])))
        if case .l = r.blocks[0] {} else { XCTFail("blocks[0] is not L") }
        let b = boards(r)[0]
        XCTAssertEqual(b.map { $0.0 }, ["todo", "doing", "done"])
        let beta = b[0].1[0]
        XCTAssertEqual(beta.text, "Beta"); XCTAssertEqual(beta.sub, "250")
        XCTAssertEqual(beta.act!.args["value"], "doing") // următoarea coloană
        // atingerea mută cardul
        let moved = run(v, beta.act!.cmd, beta.act!.args)
        let p = try XCTUnwrap(put(moved))
        XCTAssertTrue(p.write[0].1.contains("status: doing"))
        XCTAssertEqual(p.then!.cmd, "view_board")
        XCTAssertEqual(p.then!.args["group"], "status")
        apply(v, moved)
        let again = boards(report(run(v, p.then!.cmd, p.then!.args)))[0]
        XCTAssertEqual(again.map { $0.0 }, ["doing", "done"])
        XCTAssertEqual(again[0].1.count, 2)
        // ultima coloană revine la prima; fără grupare: eroare
        XCTAssertEqual(b[2].1[0].act!.args["value"], "todo")
        XCTAssertTrue(isFail(run(v, "view_board", base)))
        // valoarea goală șterge proprietatea
        let rp = try XCTUnwrap(put(run(v, "act_set_prop", ["path": "Projects/Alpha.md", "key": "status", "value": "", "again": ""])))
        XCTAssertFalse(rp.write[0].1.contains("status:"))
        XCTAssertNil(rp.then)
    }

    func testCalendarView() throws {
        let v = vault()
        v.put("Projects/Delta.md", "---\ntags: [project]\ndue: 2026-12-24\n---\n")
        let r = report(run(v, "view_calendar", with(["date": "due", "month": "2026-12"])))
        guard case .h(let h0) = r.blocks[0], case .grid(let head, let gcells) = r.blocks[1] else { return XCTFail("unexpected blocks") }
        XCTAssertEqual(h0, "@t_my|@t_m12|2026")
        XCTAssertEqual(head.count, 7)
        let cells = gcells.filter { !$0.label.isEmpty }
        XCTAssertEqual(cells.count, 31)
        let c19 = try XCTUnwrap(cells.first { $0.label == "[19]" })
        XCTAssertEqual(c19.path, "Projects/Beta.md"); XCTAssertEqual(c19.count, 1)
        let c24 = try XCTUnwrap(cells.first { $0.label == "24" })
        XCTAssertNil(c24.path); XCTAssertEqual(c24.count, 2)
        XCTAssertEqual(c24.act!.cmd, "act_view_day")
        let day = report(run(v, c24.act!.cmd, c24.act!.args))
        XCTAssertEqual(items(day.blocks[1]).count, 2)
        XCTAssertEqual(lists(r).last!.count, 3 + 1)
        let nav = items(r.blocks[2])
        XCTAssertEqual(nav[0].act!.args["month"], "2026-11"); XCTAssertEqual(nav[1].act!.args["month"], "2027-01")
        // primul rând începe în ziua săptămânii potrivite: 1 dec 2026 e marți
        XCTAssertEqual(gcells.prefix(while: { $0.label.isEmpty }).count, 1)
    }

    func testTimelineView() throws {
        let v = vault()
        let r = report(run(v, "view_timeline", with(["date": "start", "end": "end"])))
        let lines = TaskKit.nl(mono(r.blocks[0]))
        XCTAssertTrue(lines[0].contains("2026-01-10") && lines[0].contains("2026-03-05"))
        XCTAssertTrue(lines.contains { $0.hasPrefix("Alpha") && $0.contains("█") })
        XCTAssertTrue(lines.count >= 4)
        let its = items(r.blocks[1])
        XCTAssertEqual(its[0].text, "Alpha")
        XCTAssertEqual(its[0].sub, "2026-01-10 → 2026-03-05")
        XCTAssertEqual(its.first { $0.text == "Gamma" }?.sub, "2026-03-01") // fără sfârșit
    }

    func testChartView() throws {
        let v = vault()
        let bar = mono(report(run(v, "view_chart", with(["group": "status", "value": "cost", "op": "sum", "kind": "bar"]))).blocks[0])
        XCTAssertTrue(TaskKit.nl(bar)[0].hasPrefix("todo")); XCTAssertTrue(bar.contains("250")); XCTAssertTrue(bar.contains("█"))
        let cnt = mono(report(run(v, "view_chart", with(["group": "client"]))).blocks[0])
        XCTAssertTrue(cnt.contains("Acme") && cnt.contains("2"))
        let pie = mono(report(run(v, "view_chart", with(["group": "status", "kind": "pie"]))).blocks[0])
        XCTAssertTrue(pie.contains("33%"))
        let line = mono(report(run(v, "view_chart", with(["group": "=month(due)", "value": "cost", "op": "sum", "kind": "line"]))).blocks[0])
        XCTAssertTrue(TaskKit.nl(line)[0].allSatisfy { "▁▂▃▄▅▆▇█".contains($0) })
        XCTAssertTrue(isFail(run(v, "view_chart", base)))
    }

    func testPivotView() throws {
        let v = vault()
        let t = table(report(run(v, "view_pivot", with(["rows": "status", "columns": "client", "value": "cost", "op": "sum"]))))
        XCTAssertEqual(t.cols, ["status", "Acme", "Zed", "@t_col_total"])
        XCTAssertEqual(t.rows.first { $0[0] == "doing" }, ["doing", "100", "", "100"])
        XCTAssertEqual(t.rows.last, ["Σ", "350", "50.5", "400.5"])
        let c = table(report(run(v, "view_pivot", with(["rows": "client", "columns": "status"]))))
        XCTAssertEqual(c.rows.last![try XCTUnwrap(c.cols.firstIndex(of: "@t_col_total"))], "3")
    }

    func testQueryView() throws {
        let v = vault()
        let t = table(report(run(v, "query_run", ["query": "table file.name, status from #project sort cost desc"])))
        XCTAssertEqual(t.cols, ["file.name", "status"])
        XCTAssertEqual(t.rows[0][0], "Beta")
        let l = items(report(run(v, "query_run", ["query": "list from #project where status = \"done\""])).blocks[0])
        XCTAssertEqual(l.map { $0.text }, ["Gamma"])
        XCTAssertTrue(isFail(run(v, "query_run", ["query": "nonsense"])))
        // câmpurile din text se văd în interogări
        let inline = table(report(run(v, "query_run", ["query": "table rating from \"Projects\" where rating = 4"])))
        XCTAssertEqual(Md.baseName(inline.paths[0]!), "Gamma")
        // inserare ca Markdown
        let ins = edit(run(v, "query_insert", ["query": "list from #project"], path: "Acme.md", text: "# Acme\n", s: 7))
        XCTAssertTrue(ins.text.contains("- [[Alpha]]") && ins.text.contains("- [[Gamma]]"))
    }

    func testBadFormulaInView() throws {
        let v = vault()
        let o = run(v, "view_table", with(["cols": "X = nope(1)"]))
        XCTAssertTrue(isFail(o) && failText(o).hasPrefix("@m_bad_formula|"))
        XCTAssertTrue(isFail(run(v, "view_table", with(["filter": "1 +"]))))
        // eroare de evaluare într-o celulă nu oprește vederea
        let ok = table(report(run(v, "view_table", with(["cols": "X = regexReplace(status, \"(\", \"\")"]))))
        XCTAssertEqual(ok.rows[0][1], "#ERR")
    }
}
