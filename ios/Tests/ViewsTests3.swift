import XCTest
@testable import MindStorm

/// ViewsTest.kt: vederi salvate, instantanee în note, relații, câmpuri în text.
extension ViewsTests {
    func idx(_ t: String, _ needle: String) -> Int { KU.indexOf(Array(t), Array(needle)) }

    func testSavedViews() throws {
        let v = vault()
        let args = with(["cols": "status, cost", "sort": "-cost", "save": "Cost board"])
        let o = run(v, "view_table", args)
        let pt = try XCTUnwrap(put(o))
        XCTAssertEqual(pt.write[0].0, "Views/Cost board.md")
        XCTAssertEqual(pt.then!.cmd, "view_table")
        XCTAssertNil(pt.then!.args["save"])
        apply(v, o)
        XCTAssertEqual(Views.names(v), ["Cost board"])
        let (type, m) = try XCTUnwrap(Views.read(v, "cost board"))
        XCTAssertEqual(type, "table")
        XCTAssertEqual(m["cols"], "status, cost"); XCTAssertEqual(m["sort"], "-cost"); XCTAssertEqual(m["scope"], "#project")
        let r = table(report(run(v, "view_run", ["name": "Cost board"])))
        XCTAssertEqual(r.rows.map { $0[0] }, ["Beta", "Alpha", "Gamma"])
        XCTAssertTrue(isFail(run(v, "view_run", ["name": "nope"])))
        let lst = items(report(run(v, "views_saved")).blocks[0])
        XCTAssertEqual(lst[0].text, "Cost board"); XCTAssertEqual(lst[0].sub, "table"); XCTAssertEqual(lst[0].act!.cmd, "view_run")
        // nota vederii nu se confundă cu o notă obișnuită; ștergere cu confirmare
        XCTAssertTrue(isFail(run(v, "view_delete", ["name": "Cost board"])))
        apply(v, run(v, "view_delete", ["name": "Cost board", "confirm": "yes"]))
        XCTAssertTrue(Views.names(v).isEmpty)
        // valori cu ghilimele și virgule se păstrează
        let o2 = run(v, "view_table", ["cols": "Z = if(status == \"done\", \"yes\", \"no\"), cost", "save": "Q"])
        apply(v, o2)
        XCTAssertEqual(Views.read(v, "Q")?.1["cols"], "Z = if(status == \"done\", \"yes\", \"no\"), cost")
        // tipuri diferite: calendar și interogare
        apply(v, run(v, "view_calendar", ["date": "due", "save": "Cal"]))
        XCTAssertEqual(Views.read(v, "Cal")?.0, "calendar")
        _ = run(v, "query_run", ["query": "list from #project"])
        apply(v, .put(write: [(Views.path("Qry"), Views.defNote("query", ["query": "list from #project"], "Qry"))]))
        XCTAssertEqual(items(report(run(v, "view_run", ["name": "Qry"])).blocks[0]).count, 3)
    }

    func testSnapshots() throws {
        let v = vault()
        apply(v, run(v, "view_table", with(["cols": "status", "sort": "file.name", "save": "All"])))
        let note = "# Dash\n\nBefore\n\nAfter\n"
        let at = idx(note, "After")
        let e = edit(run(v, "view_snapshot", ["name": "All"], path: "Dash.md", text: note, s: at))
        XCTAssertTrue(e.text.contains("%% view:All:start %%\n| @t_col_note | status |"))
        XCTAssertTrue(e.text.contains("| [[Alpha]] | doing |"))
        XCTAssertTrue(e.text.contains("%% view:All:end %%"))
        XCTAssertTrue(idx(e.text, "Before") < idx(e.text, "%% view:All:start") && idx(e.text, "%% view:All:end") < idx(e.text, "After"))
        v.put("Dash.md", e.text)
        // al doilea snapshot înlocuiește blocul, nu îl dublează
        let again = edit(run(v, "view_snapshot", ["name": "All"], path: "Dash.md"))
        XCTAssertEqual(again.text.components(separatedBy: "%% view:All:start %%").count - 1, 1)
        // după o schimbare în date, refresh actualizează
        v.put("Projects/Alpha.md", v.text("Projects/Alpha.md")!.replacingOccurrences(of: "status: doing", with: "status: paused"))
        let rf = edit(run(v, "view_refresh", path: "Dash.md"))
        XCTAssertTrue(rf.text.contains("| [[Alpha]] | paused |")); XCTAssertFalse(rf.text.contains("| doing |"))
        // refresh peste tot
        let all = run(v, "view_refresh_all")
        let ap = try XCTUnwrap(put(all))
        XCTAssertEqual(ap.write.count, 1)
        XCTAssertEqual(ap.write[0].0, "Dash.md")
        XCTAssertEqual(ap.write[0].1, rf.text)
        apply(v, all)
        XCTAssertTrue(isMsg(run(v, "view_refresh", path: "Dash.md")))
        XCTAssertTrue(isMsg(run(v, "view_refresh_all")))
        XCTAssertEqual(Views.snapshotNames(rf.text), ["All"])
        XCTAssertTrue(isFail(run(v, "view_snapshot", ["name": "zzz"], path: "Dash.md")))
    }

    func testRelations() throws {
        let v = vault()
        v.put("Tasks/T3.md", "# T3\n")
        let a = edit(run(v, "relation_add", ["key": "project", "target": "Alpha"], path: "Tasks/T3.md"))
        XCTAssertTrue(a.text.contains("project: [\"[[Alpha]]\"]"))
        v.put("Tasks/T3.md", a.text)
        XCTAssertEqual(Fields.links(v, Fields.get(v, "Tasks/T3.md", "project"), "Tasks/T3.md"), ["Projects/Alpha.md"])
        XCTAssertTrue(isMsg(run(v, "relation_add", ["key": "project", "target": "Alpha"], path: "Tasks/T3.md")))
        XCTAssertTrue(isFail(run(v, "relation_add", ["key": "project", "target": "Nope"], path: "Tasks/T3.md")))
        let b = edit(run(v, "relation_add", ["key": "project", "target": "[[Beta]]"], path: "Tasks/T3.md"))
        XCTAssertTrue(b.text.contains("[[Alpha]]") && b.text.contains("[[Beta]]"))
        v.put("Tasks/T3.md", b.text)
        let r = edit(run(v, "relation_remove", ["key": "project", "target": "Alpha"], path: "Tasks/T3.md"))
        XCTAssertFalse(r.text.contains("[[Alpha]]")); XCTAssertTrue(r.text.contains("[[Beta]]"))
        let r2 = edit(run(v, "relation_remove", ["key": "project", "target": "Beta"], path: "Tasks/T3.md", text: r.text))
        XCTAssertFalse(r2.text.contains("project"))
        // două sensuri
        apply(v, run(v, "relation_two_way", ["key": "client", "back": "projects"]))
        XCTAssertEqual(Set(Fields.links(v, Fields.get(v, "Acme.md", "projects"), "Acme.md")), Set(["Projects/Alpha.md", "Projects/Beta.md"]))
        XCTAssertEqual(Fields.links(v, Fields.get(v, "Zed.md", "projects"), "Zed.md"), ["Projects/Gamma.md"])
        XCTAssertTrue(isMsg(run(v, "relation_two_way", ["key": "client", "back": "projects"])))
        // raport: spre și dinspre
        let hs = heads(report(run(v, "relations_report", path: "Projects/Alpha.md")))
        XCTAssertTrue(hs.contains("client")); XCTAssertTrue(hs.contains("@t_rel_back|project"))
        let back = heads(report(run(v, "relations_report", path: "Acme.md")))
        XCTAssertTrue(back.contains("@t_rel_back|client"))
    }

    func testInlineFieldCommands() throws {
        let v = vault()
        let rep = report(run(v, "fields_report", path: "Projects/Gamma.md"))
        XCTAssertEqual(heads(rep), ["@t_fields_props", "@t_fields_inline"])
        v.put("N.md", "---\ntitle: x\n---\n# N\nmood:: good\n- tags:: a, b\nplain\n```\ncode:: no\n```\n")
        let e = edit(run(v, "fields_to_props", path: "N.md"))
        XCTAssertTrue(e.text.contains("mood: good")); XCTAssertTrue(e.text.contains("tags: [a, b]"))
        XCTAssertFalse(e.text.contains("mood::")); XCTAssertTrue(e.text.contains("code:: no")); XCTAssertTrue(e.text.contains("plain"))
        XCTAssertTrue(isMsg(run(v, "fields_to_props", path: "Zed.md")))
        let add = edit(run(v, "fields_add", ["key": "energy", "value": "7"], path: "N.md", text: "ab", s: 1))
        XCTAssertEqual(add.text, "aenergy:: 7b")
    }
}
