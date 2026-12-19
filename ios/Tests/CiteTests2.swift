import XCTest
@testable import MindStorm

// A doua treime din CiteTest.kt: bibliografia într-o notă, comenzile bib_*, citirea și programarea cartonașelor.

let ctDeck = #"""
---
tags: [flashcards/bio]
---
# Cells

What is ATP?::Energy currency
Capital of France:::Paris
- Mitochondria is the {{c1::powerhouse}} of the {{c2::cell::part}}
The ==nucleus== holds ==DNA==

What is osmosis?
?
Movement of water
across a membrane <!--SR:!2026-12-20,3,260-->

```
code::not a card
```
"""#

final class CiteTests2: XCTestCase {
    func testBibliographyInNote() {
        let v = Vault()
        for e in Bib.parse(ctBib) { v.put("Sources/\(e.key).md", Bib.note(e)) }
        let text = "# Paper\n\nAs shown [@smith2020; @lee2019] and @van2021 also, see [@ghost].\n\n## References\n\nold\n\n## After\n\nend\n"
        XCTAssertEqual(Bib.cited(text), ["smith2020", "lee2019", "van2021", "ghost"])
        XCTAssertEqual(Bib.cited("see [@a] and mail me@example.org and `@code`"), ["a"])
        let (t, missing) = Bib.apply(v, text, "apa", "References", false)
        XCTAssertEqual(missing, ["ghost"])
        let lee = Bib.format(Bib.sources(v)["lee2019"]!.1, "apa")
        let smith = Bib.format(Bib.sources(v)["smith2020"]!.1, "apa")
        XCTAssertTrue(t.contains("## References\n\n\(lee)\n\n\(smith)\n\nvan Beethoven"))
        XCTAssertTrue(t.contains("\n\n## After\n\nend\n"))
        XCTAssertFalse(t.contains("\nold\n"))
        // fără secțiune: se adaugă la sfârșit
        let t2 = Bib.apply(v, "Text [@lee2019].", "mla", "Works Cited", false).0
        XCTAssertTrue(t2.contains("\n\n## Works Cited\n\nLee, Min-Jun. *A Book About Notes*. Acme Press, 2019."))
        // randare: citările devin text, IEEE numerotat
        let r = Bib.apply(v, text, "apa", "References", true).0
        XCTAssertTrue(r.contains("As shown (Smith & Jones, 2020; Lee, 2019) and van Beethoven et al. (2021) also, see [@ghost]."))
        let ie = Bib.apply(v, text, "ieee", "References", true).0
        XCTAssertTrue(ie.contains("As shown [1, 2] and van Beethoven et al. [3] also"))
        XCTAssertTrue(ie.contains("[1] J. Smith and K. Jones,"))
        XCTAssertTrue(ie.contains("[3] L. van Beethoven"))
        // verificare
        v.put("Note.md", "cites [@ghost] and [@smith2020]")
        v.put("Sources/bad.md", "---\ncitekey: bad\nentrytype: misc\n---\n")
        v.put("Sources/zdup.md", "---\ncitekey: smith2020\ndoi: 10.1000/xyz123\n---\n")
        let heads: [String] = Bib.check(v).blocks.compactMap { (b: RB) -> String? in if case .h(let s) = b { return s }; return nil }
        for h in ["@t_bib_missing|1", "@t_bib_incomplete|1", "@t_bib_dup_keys|1", "@t_bib_dup_dois|1"] { XCTAssertTrue(heads.contains(h), h) }
    }

    func testBibCommands() {
        let v = Vault()
        XCTAssertEqual(sfFail(ctRun(v, "bib_import")), "@m_no_clip")
        XCTAssertEqual(sfFail(ctRun(v, "bib_import", clip: "nothing")), "@m_import_none")
        let p = sfPut(ctRun(v, "bib_import", ["folder": "Refs"], clip: ctBib))
        XCTAssertEqual(p.write.count, 3)
        XCTAssertEqual(p.write[0].0, "Refs/smith2020.md")
        XCTAssertEqual(p.msg, "@m_bib_imported|3|0")
        for (path, t) in p.write { v.put(path, t) }
        XCTAssertEqual(sfPut(ctRun(v, "bib_import", ["folder": "Refs"], clip: ctBib)).msg, "@m_bib_imported|0|3")
        // citare
        v.put("N.md", "Start  end")
        let c = sfEdit(ctRun(v, "bib_cite", ["find": "smith deep"], path: "N.md", s: 6))
        XCTAssertEqual(c.text, "Start [@smith2020] end")
        XCTAssertEqual(c.s, 6 + "[@smith2020]".count)
        let it = sfEdit(ctRun(v, "bib_cite", ["find": "lee", "mode": "intext", "style": "chicago"], path: "N.md", s: 6))
        XCTAssertEqual(it.text, "Start (Lee 2019) end")
        XCTAssertEqual(sfFail(ctRun(v, "bib_cite", ["find": "zzz"], path: "N.md")), "@m_bib_nomatch")
        XCTAssertEqual(sfFail(ctRun(v, "bib_cite", ["find": " "], path: "N.md")), "@m_no_find")
        // listă de referințe
        XCTAssertEqual(sfFail(ctRun(v, "bib_bibliography", path: "N.md")), "@m_bib_nocite")
        v.put("M.md", "x [@lee2019]")
        let b = sfEdit(ctRun(v, "bib_bibliography", ["style": "apa", "title": "References", "render": "no"], path: "M.md"))
        XCTAssertEqual(b.text, "x [@lee2019]\n\n## References\n\nLee, M.-J. (2019). *A Book About Notes* (2nd ed.). Acme Press.\n")
        // export și verificare
        guard case .share(let name, let bytes, _) = ctRun(v, "bib_export") else { return XCTFail("bib_export") }
        XCTAssertEqual(name, "library.bib")
        XCTAssertEqual(Bib.parse(String(decoding: bytes, as: UTF8.self)).count, 3)
        guard case .share(_, let cited, _) = ctRun(v, "bib_export", ["scope": "cited"], path: "M.md") else { return XCTFail("bib_export cited") }
        XCTAssertEqual(Bib.parse(String(decoding: cited, as: UTF8.self)).map { $0.key }, ["lee2019"])
        XCTAssertEqual(sfFail(ctRun(Vault(), "bib_export")), "@m_bib_none")
        _ = sfShow(ctRun(v, "bib_check"))
        if case .t = sfShow(ctRun(v, "bib_list")).blocks[0] {} else { XCTFail("bib_list: tabel") }
        if case .h = sfShow(ctRun(Vault(), "bib_list")).blocks[0] {} else { XCTFail("bib_list gol: titlu") }
    }

    // ---------------------------------------------------------------- cartonașe

    func testSrsParse() {
        let cs = Srs.parse("Cells.md", ctDeck, "bio")
        XCTAssertEqual(cs.count, 8)
        XCTAssertEqual(cs.map { "\($0.line):\($0.idx)" }, ["5:0", "6:0", "6:1", "7:0", "7:1", "8:0", "8:1", "10:0"])
        XCTAssertEqual(cs[0].front, "What is ATP?")
        XCTAssertEqual(cs[0].back, "Energy currency")
        XCTAssertEqual(cs[2].front, "Paris")
        XCTAssertEqual(cs[2].back, "Capital of France")
        XCTAssertEqual(cs[3].front, "Mitochondria is the […] of the cell")
        XCTAssertEqual(cs[3].back, "Mitochondria is the **powerhouse** of the cell")
        XCTAssertEqual(cs[4].front, "Mitochondria is the powerhouse of the [part]")
        XCTAssertEqual(cs[5].front, "The […] holds DNA")
        XCTAssertEqual(cs[6].front, "The nucleus holds […]")
        XCTAssertEqual(cs[5].back, "The **nucleus** holds DNA")
        let m = cs[7]
        XCTAssertEqual(m.front, "What is osmosis?")
        XCTAssertEqual(m.back, "Movement of water\nacross a membrane")
        XCTAssertEqual(m.last, 13)
        XCTAssertEqual(m.sched, SrsSched(due: "2026-12-20", interval: 3, ease: 260))
        XCTAssertNil(cs[0].sched)
        XCTAssertEqual(cs[0].kind, "single")
        XCTAssertEqual(cs[3].kind, "cloze")
        // pachetul vine din etichetă sau din dosar
        let v = Vault()
        v.put("Cells.md", ctDeck)
        v.put("Bio/Plain.md", "#flashcards\nq::a")
        v.put("Other.md", "no tag::here")
        XCTAssertEqual(Srs.deckOf(v, "Cells.md"), "bio")
        XCTAssertEqual(Srs.deckOf(v, "Bio/Plain.md"), "Bio")
        XCTAssertNil(Srs.deckOf(v, "Other.md"))
        XCTAssertEqual(Srs.decks(v), ["Bio", "bio"])
        XCTAssertEqual(Srs.cards(v).count, 9)
        XCTAssertEqual(Srs.cards(v, "Bio").count, 1)
        XCTAssertTrue(Srs.tagged("#flashcards/x text"))
        XCTAssertFalse(Srs.tagged("plain"))
        // multi-linie inversat
        let rv = Srs.parse("R.md", "Q line\n??\nA line", "d")
        XCTAssertEqual(rv.map { $0.front + "|" + $0.back }, ["Q line|A line", "A line|Q line"])
        // câmpuri inline între paranteze nu sunt cartonașe
        XCTAssertTrue(Srs.parse("F.md", "- [status:: done] note", "d").isEmpty)
    }

    func testSrsScheduling() {
        XCTAssertEqual(Srs.next(nil, 0, sfToday), SrsSched(due: "2026-12-19", interval: 0, ease: 230))
        XCTAssertEqual(Srs.next(nil, 1, sfToday), SrsSched(due: "2026-12-20", interval: 1, ease: 235))
        XCTAssertEqual(Srs.next(nil, 2, sfToday), SrsSched(due: "2026-12-20", interval: 1, ease: 250))
        XCTAssertEqual(Srs.next(nil, 3, sfToday), SrsSched(due: "2026-12-23", interval: 4, ease: 265))
        let s1 = SrsSched(due: "2026-12-19", interval: 1, ease: 250)
        XCTAssertEqual(Srs.next(s1, 2, sfToday).interval, 3)
        let s3 = SrsSched(due: "2026-12-19", interval: 10, ease: 250)
        XCTAssertEqual([1, 2, 3].map { Srs.next(s3, $0, sfToday).interval }, [12, 25, 33])
        // nu coboară sub 130
        XCTAssertEqual(Srs.next(SrsSched(due: "2026-12-19", interval: 5, ease: 135), 0, sfToday).ease, 130)
        // ordinea: good > hard, easy > good
        for iv in 1...40 {
            for ease in [130, 200, 250, 300] {
                let s = SrsSched(due: sfToday, interval: iv, ease: ease)
                let h = Srs.next(s, 1, sfToday).interval
                let g = Srs.next(s, 2, sfToday).interval
                let e = Srs.next(s, 3, sfToday).interval
                XCTAssertTrue(h < g && g < e, "\(iv)/\(ease)")
            }
        }
        // comentariul de programare
        let l = "front::back <!--SR:!2026-12-20,3,260!new-->"
        XCTAssertEqual(Srs.entries(l), [SrsSched(due: "2026-12-20", interval: 3, ease: 260), nil])
        XCTAssertEqual(Srs.strip(l), "front::back")
        XCTAssertTrue(Srs.entries("no comment").isEmpty)
        let cs = Srs.parse("A.md", "a:::b", "d")
        let t = Srs.setSched("a:::b", cs[1], 2, SrsSched(due: "2026-12-25", interval: 6, ease: 250))
        XCTAssertEqual(t, "a:::b <!--SR:!new!2026-12-25,6,250-->")
        let t2 = Srs.setSched(t, Srs.parse("A.md", t, "d")[0], 2, SrsSched(due: "2026-12-20", interval: 1, ease: 250))
        XCTAssertEqual(t2, "a:::b <!--SR:!2026-12-20,1,250!2026-12-25,6,250-->")
        XCTAssertEqual(Srs.resetAll(t2), "a:::b")
        XCTAssertEqual(Srs.hash("x"), Srs.hash("x"))
        XCTAssertNotEqual(Srs.hash("x"), Srs.hash("y"))
        XCTAssertEqual(Srs.hash("abc").count, 8)
    }
}
