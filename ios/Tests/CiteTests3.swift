import XCTest
@testable import MindStorm

// Ultima treime din CiteTest.kt: sesiunea de învățat, crearea de cartonașe, captură, semne de carte, căutări salvate, harta minții.

private func ctJson(_ s: String) -> [String: Any]? { (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any] }

final class CiteTests3: XCTestCase {
    func testSrsSession() {
        let v = Vault()
        v.put("Cells.md", ctDeck)
        // coada: întâi scadentele, apoi cele noi (fără cartea programată pe mâine)
        let q = Srs.queue(Srs.cards(v), sfToday, 3)
        XCTAssertEqual(q.map { "\($0.line):\($0.idx)" }, ["5:0", "6:0", "6:1"])
        // raportul de întrebare
        let rv = sfShow(ctRun(v, "srs_review", ["deck": "", "newcards": "20"]))
        XCTAssertEqual(rv.title, "@t_srs_title|0|7")
        guard case .l(let its) = rv.blocks[2], let show = its[0].act else { return XCTFail("lista de întrebări") }
        XCTAssertEqual(show.cmd, "act_srs_show")
        // răspunsul
        let ans = sfShow(ctRun(v, "act_srs_show", show.args))
        guard case .l(let grades) = ans.blocks[ans.blocks.count - 1], let good = grades[2].act else { return XCTFail("notele") }
        XCTAssertEqual(grades.map { $0.text }, ["@t_srs_again|0", "@t_srs_hard|1", "@t_srs_good|1", "@t_srs_easy|4"])
        XCTAssertEqual(good.cmd, "act_srs_grade")
        // nota: textul se rescrie și sesiunea continuă
        let g = sfPut(ctRun(v, "act_srs_grade", good.args))
        XCTAssertEqual(g.then?.cmd, "srs_review")
        let newText = g.write[0].1
        XCTAssertTrue(newText.contains("What is ATP?::Energy currency <!--SR:!2026-12-20,1,250-->"))
        v.put("Cells.md", newText)
        XCTAssertEqual(Srs.parse("Cells.md", newText, "bio")[0].sched, SrsSched(due: "2026-12-20", interval: 1, ease: 250))
        // o carte din grup: cealaltă rămâne nouă
        guard let c61 = Srs.cards(v).first(where: { $0.line == 6 && $0.idx == 1 }) else { return XCTFail("cartea 6/1") }
        var a2 = Srs.args(c61, "", "20")
        a2["grade"] = "3"
        XCTAssertTrue(sfPut(ctRun(v, "act_srs_grade", a2)).write[0].1.contains("Capital of France:::Paris <!--SR:!new!2026-12-23,4,265-->"))
        // textul s-a schimbat între timp: acțiunea e refuzată
        var stale = Srs.args(Srs.cards(v)[1], "", "20")
        stale["grade"] = "2"
        v.put("Cells.md", newText.replacingOccurrences(of: "Capital of France", with: "Capital of Spain"))
        XCTAssertEqual(sfFail(ctRun(v, "act_srs_grade", stale)), "@m_task_moved")
        XCTAssertEqual(sfFail(ctRun(v, "act_srs_show", stale)), "@m_task_moved")
        // sesiune goală
        let empty = sfShow(ctRun(Vault(), "srs_review"))
        XCTAssertEqual(empty.title, "@c_srs_review")
        if case .h(let d) = empty.blocks[0] { XCTAssertEqual(d, "@t_srs_done") } else { XCTFail("sesiune goală") }
        // statistici și cartonașele notei
        let st = sfShow(ctRun(v, "srs_stats"))
        guard case .h(let tot) = st.blocks[0], case .t(_, let r1, _) = st.blocks[1], case .t(_, let r3, _) = st.blocks[3] else { return XCTFail("statistici") }
        XCTAssertEqual(tot, "@t_srs_totals|8|6|0|0")
        XCTAssertEqual(r1[0], ["bio", "8", "6", "0", "0"])
        XCTAssertEqual(r3.count, 7)
        if case .h(let none) = sfShow(ctRun(Vault(), "srs_stats")).blocks[0] { XCTAssertEqual(none, "@t_srs_none") } else { XCTFail("fără cartonașe") }
        guard case .t(_, let rows, _) = sfShow(ctRun(v, "srs_cards", path: "Cells.md")).blocks[0] else { return XCTFail("cartonașele notei") }
        XCTAssertEqual(rows.count, 8)
        XCTAssertEqual(rows[0][2], "2026-12-20")
        XCTAssertEqual(rows[1][2], "—")
        v.put("Plain.md", "x")
        if case .h(let nd) = sfShow(ctRun(v, "srs_cards", path: "Plain.md")).blocks[0] { XCTAssertEqual(nd, "@t_srs_no_deck") } else { XCTFail("nota fără pachet") }
        // reset
        XCTAssertEqual(sfFail(ctRun(v, "srs_reset", path: "Cells.md")), "@m_confirm")
        XCTAssertFalse(sfEdit(ctRun(v, "srs_reset", ["confirm": "yes"], path: "Cells.md")).text.contains("<!--SR"))
        XCTAssertEqual(sfFail(ctRun(v, "srs_reset", ["confirm": "yes"], path: "Plain.md")), "@m_nothing_changed")
    }

    func testSrsCreate() {
        let v = Vault()
        v.put("N.md", "# Notes\n\nline one\nline two")
        let e = sfEdit(ctRun(v, "srs_new", ["question": "2+2", "answer": "4", "reverse": "no"], path: "N.md", s: 10))
        XCTAssertTrue(e.text.hasPrefix("---\ntags: [flashcards]\n---\n# Notes\n\nline one\n2+2::4\nline two"))
        XCTAssertEqual(e.s, sfIdx(e.text, "2+2::4") + 6)
        let rev = sfEdit(ctRun(v, "srs_new", ["question": "a", "answer": "b", "reverse": "yes"], path: "N.md", text: "#flashcards\nx", s: 0))
        XCTAssertEqual(rev.text, "#flashcards\na:::b\nx")
        XCTAssertNotNil(sfFail(ctRun(v, "srs_new", ["question": "", "answer": "b"], path: "N.md")))
        // cloze pe selecție
        let t = "The sky is blue and {{c1::grass}} is green"
        let c = sfEdit(ctRun(v, "srs_cloze", path: "N.md", text: "#flashcards\n" + t, s: 12 + 4, e: 12 + 11))
        XCTAssertTrue(c.text.contains("{{c2::"))
        // în Kotlin textul rezultat nu se compară; aici da (construit din selecția „sky is ”)
        XCTAssertEqual(c.text, "#flashcards\nThe {{c2::sky is }}blue and {{c1::grass}} is green")
        XCTAssertEqual(sfFail(ctRun(v, "srs_cloze", path: "N.md")), "@m_no_selection")
    }

    // ---------------------------------------------------------------- captură, semne de carte, căutări, harta minții

    func testCaptureAndBookmarks() {
        let v = Vault()
        let c1 = sfPut(ctRun(v, "capture", ["thought": "Call Ann"]))
        XCTAssertEqual(c1.write.count, 1)
        XCTAssertEqual(c1.write[0].0, "Inbox.md")
        XCTAssertEqual(c1.write[0].1, "# Inbox\n- 10:00 Call Ann\n")
        v.put("Inbox.md", c1.write[0].1)
        let c2 = sfPut(ctRun(v, "capture", ["thought": "Buy milk", "task": "yes"]))
        XCTAssertEqual(c2.write[0].1, "# Inbox\n- 10:00 Call Ann\n- [ ] 10:00 Buy milk\n")
        XCTAssertEqual(c2.msg, "@m_captured|Inbox")
        let d = sfPut(ctRun(v, "capture", ["thought": "Idea", "to": "daily"]))
        XCTAssertEqual(d.write[0].0, "Daily/2026-12-19.md")
        XCTAssertTrue(TaskKit.trimEnd(d.write[0].1).hasSuffix("- 10:00 Idea"))
        XCTAssertNotNil(sfFail(ctRun(v, "capture", ["thought": " "])))

        v.put("Notes/Alpha.md", "a")
        v.put("Notes/Beta.md", "b")
        v.put("Other/Beta.md", "dup name")
        let b = sfPut(ctRun(v, "bookmark_add", path: "Notes/Alpha.md"))
        XCTAssertEqual(b.write[0].0, "Bookmarks.md")
        XCTAssertEqual(b.write[0].1, "# Bookmarks\n- [[Alpha]]\n")
        v.put("Bookmarks.md", b.write[0].1)
        XCTAssertNotNil(sfFail(ctRun(v, "bookmark_add", path: "Notes/Alpha.md")))
        let b2 = sfPut(ctRun(v, "bookmark_add", path: "Notes/Beta.md"))
        XCTAssertTrue(b2.write[0].1.hasSuffix("- [[Notes/Beta]]\n"))
        v.put("Bookmarks.md", b2.write[0].1)
        guard case .l(let items) = sfShow(ctRun(v, "bookmarks")).blocks[0] else { return XCTFail("semnele de carte") }
        XCTAssertEqual(items.map { $0.text + "|" + ($0.path ?? "nil") }, ["Alpha|Notes/Alpha.md", "Notes/Beta|Notes/Beta.md"])
        XCTAssertFalse(sfPut(ctRun(v, "bookmark_remove", path: "Notes/Alpha.md")).write[0].1.contains("Alpha"))
        XCTAssertNotNil(sfFail(ctRun(v, "bookmark_remove", path: "Other/Beta.md")))
        if case .h = sfShow(ctRun(Vault(), "bookmarks")).blocks[0] {} else { XCTFail("fără semne de carte") }
    }

    func testSavedSearches() {
        let v = Vault()
        v.put("Alpha.md", "the quick brown fox")
        v.put("Beta.md", "lazy dog")
        let s = sfPut(ctRun(v, "search_save", ["name": "foxes", "terms": "quick fox"]))
        XCTAssertEqual(s.write[0].0, "Searches.md")
        XCTAssertEqual(s.write[0].1, "# Searches\n- foxes :: quick fox\n")
        v.put("Searches.md", s.write[0].1)
        // același nume = actualizare
        XCTAssertEqual(sfPut(ctRun(v, "search_save", ["name": "foxes", "terms": "lazy"])).write[0].1, "# Searches\n- foxes :: lazy\n")
        guard case .l(let li) = sfShow(ctRun(v, "searches")).blocks[0], let act = li[0].act else { return XCTFail("căutările salvate") }
        XCTAssertEqual(li[0].text, "foxes")
        XCTAssertEqual(li[0].sub, "quick fox")
        let hits = sfShow(ctRun(v, "act_search_run", act.args))
        XCTAssertEqual(hits.title, "@c_search_run")
        func first(_ r: VReport) -> String? { if case .l(let a) = r.blocks[1] { return a.first?.path }; return nil }
        XCTAssertEqual(first(hits), "Alpha.md")
        XCTAssertEqual(first(sfShow(ctRun(v, "search_run", ["name": "foxes"]))), "Alpha.md")
        XCTAssertEqual(first(sfShow(ctRun(v, "search_run", ["terms": "lazy"]))), "Beta.md")
        XCTAssertNotNil(sfFail(ctRun(v, "search_run")))
        XCTAssertNotNil(sfFail(ctRun(v, "search_save", ["name": "x"])))
        XCTAssertFalse(sfPut(ctRun(v, "search_delete", ["name": "foxes"])).write[0].1.contains("foxes"))
        XCTAssertNotNil(sfFail(ctRun(v, "search_delete", ["name": "nope"])))
        if case .h = sfShow(ctRun(Vault(), "searches")).blocks[0] {} else { XCTFail("fără căutări") }
    }

    func testMindMap() {
        let text = "---\ntags: [x]\n---\n# Plan\n\nIntro text\n\n## A\n- a1 [[Link|shown]]\n  - a1x ^b1\n- **a2**\n\n```\n- not a node\n```\n\n## B\n1. first\n"
        let t = MindMap.tree(text, "Plan")
        XCTAssertEqual(t.children.map { $0.text }, ["A", "B"])
        XCTAssertEqual(t.children[0].children.map { $0.text }, ["a1 shown", "a2"])
        XCTAssertEqual(t.children[0].children[0].children[0].text, "a1x")
        XCTAssertEqual(MindMap.render(t), "Plan\n├─ A\n│  ├─ a1 shown\n│  │  └─ a1x\n│  └─ a2\n└─ B\n   └─ first")
        let cv = MindMap.canvas(t)
        XCTAssertEqual(cv.nodes.count, 7)
        XCTAssertEqual(cv.edges.count, 6)
        XCTAssertEqual(cv.nodes[0].text, "Plan")
        XCTAssertEqual(cv.nodes[0].x, 0)
        XCTAssertTrue(cv.nodes.allSatisfy { $0.w == 260 })
        XCTAssertEqual(Set(cv.nodes.map { $0.id }).count, cv.nodes.count)
        // JSON valid, cu toate muchiile spre noduri existente
        let j = ctJson(CanvasIo.write(cv))
        XCTAssertEqual((j?["nodes"] as? [Any])?.count, 7)
        let ids = Set(cv.nodes.map { $0.id })
        XCTAssertTrue(cv.edges.allSatisfy { ids.contains($0.from) && ids.contains($0.to) })
        let v = Vault()
        v.put("P.md", text)
        guard case .mono(let mono) = sfShow(ctRun(v, "mindmap", path: "P.md")).blocks[0] else { return XCTFail("harta minții") }
        XCTAssertTrue(mono.hasPrefix("Plan\n├─ A"))
        guard case .share(let name, let bytes, _) = ctRun(v, "mindmap_canvas", path: "P.md") else { return XCTFail("mindmap_canvas") }
        XCTAssertEqual(name, "P.canvas")
        XCTAssertEqual((ctJson(String(decoding: bytes, as: UTF8.self))?["nodes"] as? [Any])?.count, 7)
        v.put("Empty.md", "just text")
        XCTAssertNotNil(sfFail(ctRun(v, "mindmap_canvas", path: "Empty.md")))
        XCTAssertNotNil(Commands.find("mindmap"))
    }
}
