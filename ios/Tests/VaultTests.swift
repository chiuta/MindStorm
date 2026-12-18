import XCTest
@testable import MindStorm

final class VaultTests: XCTestCase {
    private func vault() -> Vault {
        let v = Vault()
        v.put("Alpha.md", "---\ntags: [project, work/big]\nstatus: activ\ndue: 2026-12-30\naliases: [A1]\n---\n# Alpha\nSee [[Beta]] and [[Gamma#Part|g]].\n- [ ] do it 📅 2026-12-20\n- [x] done\n")
        v.put("Notes/Beta.md", "# Beta\nBack to [[Alpha]] #idea\nText about Alpha without link. ^blk1\n")
        v.put("Notes/Gamma.md", "# Gamma\n## Part\nhello world\n## Other\nbye\n![[Beta]]\n")
        v.put("Solo.md", "Lonely note with `[[NotALink]]` and #123 and #ok-tag\n")
        v.put("Proj/Two.md", "---\nstatus: gata\ndue: 2026-01-05\ntags: project\n---\nlinks [A1] [[A1]] [[Missing]]\n")
        return v
    }

    func testParsesFrontmatterLinksTagsTasks() {
        let p = Md.parse(vault().text("Alpha.md")!)
        XCTAssertEqual(p.props["status"], .s("activ"))
        XCTAssertEqual(p.props["tags"], .l([.s("project"), .s("work/big")]))
        XCTAssertEqual(p.links.map { $0.target }, ["Beta", "Gamma"])
        XCTAssertEqual(p.links[1].heading, "Part")
        XCTAssertEqual(p.links[1].alias, "g")
        XCTAssertEqual(p.tags, ["project", "work/big"])
        XCTAssertEqual(p.tasks.count, 2)
        XCTAssertEqual(p.tasks[0].due, "2026-12-20")
        XCTAssertTrue(p.tasks[1].done)
    }

    func testCodeCommentsAndNumbersAreNotTagsOrLinks() {
        let v = vault()
        XCTAssertEqual(v.info("Solo.md")!.tags, ["ok-tag"])
        XCTAssertTrue(v.info("Solo.md")!.links.isEmpty)
        let c = Md.parse("a %% [[hidden]] #hid %% b\n```\n[[code]] #code\n```\n[[shown]]")
        XCTAssertEqual(c.links.map { $0.target }, ["shown"])
        XCTAssertTrue(c.tags.isEmpty)
    }

    func testResolvesNamesPathsAndAliases() {
        let v = vault()
        XCTAssertEqual(v.resolve("Beta"), "Notes/Beta.md")
        XCTAssertEqual(v.resolve("beta"), "Notes/Beta.md")
        XCTAssertEqual(v.resolve("Notes/Beta"), "Notes/Beta.md")
        XCTAssertEqual(v.resolve("A1"), "Alpha.md")
        XCTAssertNil(v.resolve("Nope"))
    }

    func testBacklinksUnlinkedOrphansUnresolved() {
        let v = vault()
        XCTAssertEqual(v.backlinks("Alpha.md").map { $0.from }, ["Notes/Beta.md", "Proj/Two.md"])
        XCTAssertEqual(v.backlinks("Notes/Beta.md").map { $0.from }, ["Alpha.md", "Notes/Gamma.md"])
        XCTAssertEqual(v.orphans(), ["Solo.md"])
        XCTAssertEqual(v.unresolved(), ["Missing": ["Proj/Two.md"]])
        v.put("Free.md", "Mentions Gamma only in plain text")
        XCTAssertEqual(v.unlinkedMentions("Notes/Gamma.md"), ["Free.md"])
    }

    func testGraphAndLocalGraph() {
        let v = vault()
        XCTAssertTrue(v.graph().edges.contains(VEdge(from: "Alpha.md", to: "Notes/Beta.md")))
        let l = v.localGraph("Notes/Gamma.md", depth: 1)
        XCTAssertTrue(l.nodes.contains("Alpha.md") && l.nodes.contains("Notes/Beta.md") && !l.nodes.contains("Solo.md"))
    }

    func testTagsNestedAndCounts() {
        let v = vault()
        XCTAssertEqual(v.tagCounts()["project"], 2)
        XCTAssertEqual(v.tagCounts()["work"], 1)
        XCTAssertEqual(v.withTag("#work"), ["Alpha.md"])
    }

    func testSearchOperators() {
        let v = vault()
        XCTAssertEqual(v.search("tag:#work").map { $0.path }, ["Alpha.md"])
        XCTAssertEqual(v.search("hello").map { $0.path }, ["Notes/Gamma.md"])
        XCTAssertEqual(Set(v.search("path:Notes (hello OR idea)").map { $0.path }), ["Notes/Gamma.md", "Notes/Beta.md"])
        XCTAssertTrue(v.search("hello -world").isEmpty)
        XCTAssertEqual(v.search("task-todo:do").map { $0.path }, ["Alpha.md"])
        XCTAssertEqual(v.search("prop:status=activ").map { $0.path }, ["Alpha.md"])
        XCTAssertEqual(v.search("/wor.d/").map { $0.path }, ["Notes/Gamma.md"])
        XCTAssertEqual(v.search("\"hello world\"").map { $0.path }, ["Notes/Gamma.md"])
    }

    func testRenameRewritesLinks() {
        let v = vault()
        XCTAssertEqual(v.rename("Notes/Beta.md", "Notes/Delta.md"), 2)
        XCTAssertTrue(v.text("Alpha.md")!.contains("[[Delta]]"))
        XCTAssertTrue(v.text("Notes/Gamma.md")!.contains("![[Delta]]"))
        XCTAssertEqual(v.resolve("Delta"), "Notes/Delta.md")
        XCTAssertEqual(Set(v.unresolved().keys), ["Missing"])
    }

    func testDailyAndTemplates() {
        let v = Vault()
        let p = v.ensureDaily("2026-12-19")
        XCTAssertEqual(p, "Daily/2026-12-19.md")
        XCTAssertTrue(v.text(p)!.hasPrefix("# 2026-12-19"))
        XCTAssertEqual(Dates.shift("2026-12-31", 1), "2027-01-01")
        XCTAssertEqual(Dates.shift("2024-03-01", -1), "2024-02-29")
        XCTAssertEqual(v.applyTemplate("a {{yesterday}} b", title: "t", date: "2026-12-19"), "a 2026-12-18 b")
    }

    func testCreateMissingNotes() {
        let v = vault()
        XCTAssertEqual(v.createMissing(), ["Missing.md"])
        XCTAssertTrue(v.unresolved().isEmpty)
    }

    func testSectionsAndBlocks() {
        let v = vault()
        XCTAssertEqual(v.section("Notes/Gamma.md", "part"), "## Part\nhello world")
        XCTAssertEqual(v.block("Notes/Beta.md", "blk1")?.lines.last, "Text about Alpha without link.")
    }

    func testQueries() throws {
        let v = vault()
        XCTAssertEqual(try VQuery.run(v, "list from #project sort due desc").paths, ["Alpha.md", "Proj/Two.md"])
        XCTAssertEqual(try VQuery.run(v, "table file.name, status from #project where status = \"activ\"").rows, [["Alpha", "activ"]])
        XCTAssertEqual(try VQuery.run(v, "list where due < \"2026-06-01\"").paths, ["Proj/Two.md"])
        XCTAssertEqual(try VQuery.run(v, "list from #project limit 1").paths, ["Alpha.md"])
        XCTAssertEqual(try VQuery.run(v, "list from \"Notes\"").paths, ["Notes/Beta.md", "Notes/Gamma.md"])
        XCTAssertEqual(try VQuery.run(v, "tasks from #project where not done").rows.count, 1)
        XCTAssertEqual(try VQuery.run(v, "list from [[Beta]]").paths, ["Alpha.md", "Notes/Gamma.md"])
    }

    func testCanvasRoundTrip() {
        let c = CanvasIo.parse(#"{"nodes":[{"id":"a","type":"text","x":0,"y":0,"width":100,"height":50,"text":"hi"},{"id":"b","type":"file","x":200,"y":0,"width":100,"height":50,"file":"X.md"}],"edges":[{"id":"e","fromNode":"a","toNode":"b","label":"l"}]}"#)!
        XCTAssertEqual(c.nodes.count, 2)
        XCTAssertEqual(CanvasIo.parse(CanvasIo.write(c)), c)
        let g = CanvasIo.fromGraph(vault().localGraph("Alpha.md"), center: "Alpha.md")
        XCTAssertTrue(g.nodes.count >= 2 && !g.edges.isEmpty)
    }

    func testKanbanMoves() {
        let cols = Kanban.parse("## Todo\n- a\n- b\n## Done\n- c\n")
        XCTAssertEqual(cols.map { $0.name }, ["Todo", "Done"])
        let m = Kanban.move(cols, from: 0, card: 0, to: 1, at: 0)
        XCTAssertEqual(m[0].cards, ["b"])
        XCTAssertEqual(m[1].cards, ["a", "c"])
        XCTAssertEqual(Kanban.parse(Kanban.write(m)), m)
    }

    func testOutlinerOps() {
        let b = Outline.parse("- one\n  - child\n- two ^t2\n")
        XCTAssertEqual(b.map { $0.depth }, [0, 1, 0])
        XCTAssertEqual(b[2].id, "t2")
        XCTAssertEqual(Outline.move(b, 0, 1).map { $0.text }, ["two", "one", "child"])
        XCTAssertEqual(Outline.indent(b, 2)[2].depth, 1)
        XCTAssertEqual(Outline.parse(Outline.write(b)), b)
        XCTAssertEqual(Outline.cycle(nil), "TODO")
        XCTAssertNil(Outline.cycle("DONE"))
    }

    func testCardsAndSpacedRepetition() {
        let c = Cards.extract("x.md", "Capital of France::Paris\n- The {{c1::mitochondria}} is the powerhouse\n")
        XCTAssertEqual(c.count, 2)
        XCTAssertEqual(c[0].back, "Paris")
        XCTAssertEqual(c[1].back, "mitochondria")
        var s = Sched(interval: 0, ease: 2.5, reps: 0)
        s = Cards.review(s, 5); XCTAssertEqual(s.interval, 1)
        s = Cards.review(s, 5); XCTAssertEqual(s.interval, 6)
        s = Cards.review(s, 5); XCTAssertGreaterThan(s.interval, 6)
        XCTAssertEqual(Cards.review(s, 1), Sched(interval: 1, ease: s.ease, reps: 0))
    }

    func testMeetingNote() {
        var s = Session(id: "s1", title: "Planning", createdAt: 0, lang: "en")
        s.place = "Hall"
        s.participants = [Participant(id: "p1", name: "Ana")]
        s.notes = [
            Note(id: "1", atMs: 1000, text: "Ship it", speakerId: "p1", importance: .important, kind: .decision),
            Note(id: "2", atMs: 2000, text: "Call vendor", speakerId: "p1", importance: .none, kind: .action),
            Note(id: "3", atMs: 3000, text: "Idea", speakerId: nil, importance: .principle, kind: .note),
        ]
        let md = MeetingNote.render(s)
        let v = Vault()
        v.put(MeetingNote.path(s), md)
        let p = v.info(MeetingNote.path(s))!
        XCTAssertTrue(p.tags.contains("meeting"))
        XCTAssertTrue(p.links.contains { $0.target == "Ana" })
        XCTAssertEqual(p.tasks.count, 1)
        XCTAssertTrue(md.contains("## Decisions"))
    }

    func testHtmlRenderEscapesAndLinks() {
        let v = vault()
        let h = VHtml.render("# T <b>\n**bold** [[Beta]] [[Nope]] ==hi== #tag\n> [!note] Hello\n> body\n- [x] done\n```\n<x>\n```", v, "Alpha.md")
        XCTAssertTrue(h.contains("&lt;b&gt;"))
        XCTAssertTrue(h.contains("<strong>bold</strong>"))
        XCTAssertTrue(h.contains("class=\"wl\" href=\"Beta.html\""))
        XCTAssertTrue(h.contains("wl missing"))
        XCTAssertTrue(h.contains("<mark>hi</mark>"))
        XCTAssertTrue(h.contains("callout note"))
        XCTAssertTrue(h.contains("checked"))
        XCTAssertTrue(h.contains("&lt;x&gt;"))
        XCTAssertFalse(h.contains("<x>"))
        XCTAssertNotNil(VHtml.site(v)["index.html"])
    }

    func testStoreRejectsUnsafePaths() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("vault-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        XCTAssertTrue(VaultStore.save(dir, "a/b.md", "# B"))
        XCTAssertEqual(VaultStore.load(dir).paths, ["a/b.md"])
        for bad in ["../x.md", "/etc/x.md", "a/../../x.md"] { XCTAssertFalse(VaultStore.save(dir, bad, "x"), bad) }
        try? FileManager.default.removeItem(at: dir)
    }

    func testLineOpsIndentMoveTodo() {
        let txt = "- one\n  - child\n- two\n- three"
        XCTAssertEqual(LineOps.indent(txt, 2).0, "- one\n  - child\n  - two\n- three")
        XCTAssertEqual(LineOps.indent(txt, 0).0, txt)
        XCTAssertEqual(LineOps.outdent(txt, 1).0, "- one\n- child\n- two\n- three")
        let up = LineOps.move(txt, 2, -1)
        XCTAssertEqual(up.0, "- two\n- one\n  - child\n- three")
        XCTAssertEqual(up.1, 0)
        let down = LineOps.move(txt, 0, 1)
        XCTAssertEqual(down.0, "- two\n- one\n  - child\n- three")
        XCTAssertEqual(down.1, 1)
        XCTAssertEqual(LineOps.move(txt, 3, 1).0, txt)
        XCTAssertEqual(LineOps.cycleTodo("- one", 0).0, "- TODO one")
        XCTAssertEqual(LineOps.cycleTodo("- TODO one", 0).0, "- DOING one")
        XCTAssertEqual(LineOps.cycleTodo("- DOING one", 0).0, "- DONE one")
        XCTAssertEqual(LineOps.cycleTodo("- DONE one", 0).0, "- one")
        XCTAssertEqual(LineOps.lineAt("a\nb\nc", 4), 2)
        XCTAssertEqual(LineOps.offsetOf("a\nb\nc", 2), 4)
    }

    func testKanbanRewriteKeepsHeader() {
        let txt = "---\nkanban-plugin: board\n---\n\n# My board\n\n## Todo\n- a\n## Done\n- b\n"
        XCTAssertTrue(Kanban.isBoard(txt))
        let cols = Kanban.move(Kanban.parse(txt), from: 0, card: 0, to: 1, at: 0)
        let out = Kanban.rewrite(txt, cols)
        XCTAssertTrue(out.hasPrefix("---\nkanban-plugin: board\n---\n\n# My board"))
        XCTAssertEqual(Kanban.parse(out), cols)
        XCTAssertTrue(Kanban.isBoard(Kanban.template))
        XCTAssertEqual(Kanban.parse(Kanban.template).map { $0.name }, ["To do", "Doing", "Done"])
    }
}
