import XCTest
@testable import MindStorm

/// Continuarea lui AnalysisTests.swift: testele `similar`, `stats`, `goals` și asertările de analiză din `registry` (OpsTest.kt).
extension AnalysisTests {
    func testSimilar() throws {
        let v = Vault()
        v.put("Cats.md", "cats purr and cats hunt mice; a cat sleeps all day, cats love warm sofas\n")
        v.put("Kittens.md", "kittens are young cats; kittens purr, hunt toys and sleep on warm sofas\n")
        v.put("Rust.md", "rust compiler borrows memory safely; cargo builds crates and tests\n")
        v.put("Cargo.md", "cargo builds rust crates, runs tests and the compiler checks memory\n")
        v.put("Cooking.md", "boil water, add salt and pasta, stir the sauce and serve warm\n")
        let s = Similar(v)
        let cats = try s.similar("Cats.md", 3)
        XCTAssertEqual(cats[0].0, "Kittens.md")
        let rust = try s.similar("Rust.md", 3)
        XCTAssertEqual(rust[0].0, "Cargo.md")
        let kw = try s.keywords("Cats.md", 3).map { $0.0 }
        XCTAssertTrue(kw.contains("cats"))
        XCTAssertTrue(s.pairs(0.2).contains { ($0.0 == "Cats.md" && $0.1 == "Kittens.md") || ($0.0 == "Cargo.md" && $0.1 == "Rust.md") })
        let r = report(run(v, "similar_notes", path: "Cats.md"))
        XCTAssertEqual(lItems(r.blocks[0])[0].path, "Kittens.md")
        v.put("Cats.md", (v.text("Cats.md") ?? "") + "[[Kittens]]\n")
        let sl = report(run(v, "similar_links", path: "Cats.md"))
        XCTAssertTrue(texts(sl).allSatisfy { $0 != "Kittens" })
        let k = report(run(v, "keywords", path: "Cats.md"))
        XCTAssertEqual(lItems(k.blocks[0])[0].act?.cmd, "tag_add_note")
        v.put("Kittens.md", "---\ntags: [pets]\n---\n" + (v.text("Kittens.md") ?? ""))
        let ts = report(run(v, "tag_suggest", path: "Cats.md"))
        XCTAssertEqual(lItems(ts.blocks[0])[0].text, "#pets")
        let dup = report(run(v, "duplicates_similar", ["threshold": "0.2"]))
        XCTAssertTrue(texts(dup).contains { $0.contains("≈") })
        let ins = edit(run(v, "related_insert", ["count": "2", "heading": "Related"], path: "Cats.md"))
        XCTAssertTrue(ins.contains("## Related\n\n- [[Kittens]]"))
    }

    func testStats() {
        let s = TextStats.of("The cat sat. It was happy! Is it? Yes.\n\nSecond paragraph here.")
        XCTAssertEqual(s.words, 12)
        XCTAssertEqual(s.sentences, 5)
        XCTAssertEqual(s.paragraphs, 2)
        XCTAssertEqual(TextStats.syllables("cat"), 1)
        XCTAssertEqual(TextStats.syllables(String("paragraph".prefix(5))), 2)
        XCTAssertEqual(max(TextStats.syllables("table", "en"), 2), 2)
        XCTAssertEqual(TextStats.syllables("make", "en"), 1)
        XCTAssertEqual(TextStats.syllables("make", "ro"), 2)
        XCTAssertEqual(TextStats.reading(0), 0); XCTAssertEqual(TextStats.reading(120), 1); XCTAssertEqual(TextStats.reading(201), 2)
        XCTAssertNotNil(TextStats.flesch(s))
        XCTAssertNil(TextStats.flesch(TextStats.of("")))
        XCTAssertEqual(TextStats.words("well-known don't 2026-12-19 x").count - 1, 3)

        let v = Vault()
        v.put("A.md", "---\ngoal: 10\ncreated: 2026-11-05\n---\nOne two three four five #t [[B]]\n- [ ] task\n")
        v.put("B.md", "# B\nword word word frequency frequency\n"); v.put("2026-12-01.md", "daily\n")
        let ns = report(run(v, "note_stats", path: "A.md", text: v.text("A.md"), s: 4, e: 19))
        XCTAssertEqual(ns.blocks.filter { isL($0) }.count, 2)
        XCTAssertEqual(lItems(ns.blocks[0])[0].text, "@t_s_words")
        let vs = report(run(v, "vault_stats"))
        XCTAssertEqual(lItems(vs.blocks[0])[0].sub, "3")
        let wf = report(run(v, "word_freq", ["scope": "", "top": "2", "min": "4"]))
        let first = tRows(wf.blocks[0])[0][0]
        XCTAssertEqual(first == "word" ? "frequency" : first, "frequency")
        let wfThis = report(run(v, "word_freq", ["scope": "this", "min": "3"], path: "B.md"))
        XCTAssertEqual(tRows(wfThis.blocks[0])[0][0], "word")
        let cnt = msg(run(v, "count_selection", path: "A.md", text: "alpha beta gamma", s: 0, e: 10))
        XCTAssertEqual(cnt, "@m_counts|2|10|1")
        let tl = report(run(v, "stats_timeline"))
        XCTAssertEqual(tRows(tl.blocks[0]).map { $0[0] }, ["2026-11", "2026-12"])
    }

    func testGoals() {
        let v = Vault()
        v.put("A.md", "---\ngoal: 10\n---\none two three four five\n"); v.put("B.md", "---\nword-goal: 4\n---\na b c d e f\n"); v.put("C.md", "no goal\n")
        let rep = report(run(v, "goals_report"))
        XCTAssertEqual(hText(rep.blocks[0]), "@t_goal_total|11|14|79")
        let rows = tRows(rep.blocks[1])
        XCTAssertEqual(rows[0][0], "B"); XCTAssertEqual(rows[0][3], "150%")
        XCTAssertEqual(msg(run(v, "goal_progress", path: "A.md", text: v.text("A.md"))), "@m_goal|5|10|50")
        XCTAssertTrue(isFail(run(v, "goal_progress", path: "C.md", text: "x")))
        XCTAssertEqual(edit(run(v, "goal_set", ["words": "500"], path: "C.md", text: "x")), "---\ngoal: 500\n---\nx")
        XCTAssertEqual(edit(run(v, "goal_set", ["words": "0"], path: "C.md", text: "---\ngoal: 5\n---\nx")), "x")
        XCTAssertTrue(isFail(run(v, "goal_set", ["words": "abc"], path: "C.md", text: "x")))
        XCTAssertTrue(texts(report(run(Vault(), "goals_report"))).contains("@t_no_goals"))
    }

    /// Din `registry`: doar asertările despre comenzile de analiză (lista completă se verifică la îmbinare, în `Commands.all`).
    func testRegistry() {
        let cmds = AnalysisTests.cmds
        for c in cmds { XCTAssertNotNil(Opts.byId[c.opt], "opțiune lipsă pentru \(c.id)") }
        let ids = cmds.map { $0.id }
        XCTAssertEqual(ids.count, Set(ids).count)
        XCTAssertEqual(ids.count, 25)
        // fiecare comandă merge pe un vault gol fără excepții (poate eșua cu mesaj, dar nu se oprește)
        let v = Vault()
        for c in cmds { _ = run(v, c.id, path: c.needsNote ? "N.md" : nil, text: "text") }
        func available(_ o: Options, _ hasNote: Bool) -> [Cmd] {
            cmds.filter { o.on($0.opt) && (hasNote || !$0.needsNote) && !$0.id.hasPrefix("act_") }
        }
        let on = Set(available(Options(), true).map { $0.opt })
        XCTAssertTrue(["health", "graph_stats", "similar", "stats", "goals"].allSatisfy { on.contains($0) })
        let off = Options()
        off.set("graph_stats", false)
        XCTAssertTrue(available(off, true).allSatisfy { $0.opt != "graph_stats" })
    }
}
