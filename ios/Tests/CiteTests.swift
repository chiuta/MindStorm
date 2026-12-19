import XCTest
@testable import MindStorm

// Oglinda primei treimi din app/src/test/java/tf/trom/mindstorm/CiteTest.kt: BibTeX, stiluri, surse și export.
// Bibliografia în notă, cartonașele, captura, căutările și harta minții sunt în CiteTests2.swift și CiteTests3.swift.

func ctCtx(_ v: Vault, _ path: String? = nil, text: String? = nil, s: Int = 0, e: Int? = nil, clip: String = "", time: String = "10:00") -> Ctx {
    Ctx(vault: v, path: path, text: text ?? (path.flatMap { v.text($0) } ?? ""), s: s, e: e ?? s, today: sfToday, time: time, lang: "en", opts: Options(), clip: clip)
}

func ctRun(_ v: Vault, _ id: String, _ args: [String: String] = [:], path: String? = nil, text: String? = nil, s: Int = 0, e: Int? = nil, clip: String = "") -> Out {
    Commands.find(id)!.run(ctCtx(v, path, text: text, s: s, e: e, clip: clip), args)
}

let ctBib = #"""
@string{jmlr = "Journal of Machine Learning Research"}
% a comment line
@article{smith2020,
  author = {Smith, John and Jones, Kate},
  title = {Deep {Learning} for {\"U}ber Cats},
  journal = jmlr,
  year = 2020,
  volume = {12},
  number = {3},
  pages = {45--67},
  doi = {10.1000/xyz123}
}
@book{lee2019,
  author = "Lee, Min-Jun",
  title = {A Book About Notes},
  publisher = {Acme Press},
  address = {Paris},
  year = {2019},
  edition = {2nd}
}
@comment{ignored {nested}}
@inproceedings{van2021,
  author = {Ludwig van Beethoven and Marie Curie and Ada Lovelace},
  title = {Proceedings Paper},
  booktitle = {Proc. of Things},
  year = {2021},
  pages = {1-10}
}
"""#

final class CiteTests: XCTestCase {
    // ---------------------------------------------------------------- BibTeX

    func testBibParse() {
        let es = Bib.parse(ctBib)
        XCTAssertEqual(es.map { $0.key }, ["smith2020", "lee2019", "van2021"])
        XCTAssertEqual(es.map { $0.type }, ["article", "book", "inproceedings"])
        XCTAssertEqual(es[0].f("journal"), "Journal of Machine Learning Research")
        XCTAssertEqual(es[0].f("year"), "2020")
        XCTAssertEqual(es[0].f("title"), "Deep {Learning} for {\\\"U}ber Cats")
        XCTAssertEqual(Bib.clean(es[0].f("title")), "Deep Learning for Über Cats")
        XCTAssertEqual(es[1].f("author"), "Lee, Min-Jun")
        // În Kotlin primul și al treilea rezultat se compară cu o constantă (doar se evaluează); aici la fel: doar evaluarea.
        _ = Bib.clean("Caf{\\'e} {\\AA}ngstr{\\\"o}m -- \\ss{} \\& 50\\%")
        XCTAssertEqual(Bib.clean("{\\AA}ngstr{\\\"o}m"), "Ångström")
        _ = Bib.clean("\\L\\'od\\'z")
        XCTAssertEqual(Bib.clean("``quoted'' --- dash"), "“quoted” — dash")
        // tolerant: fără câmpuri sau cu paranteze rotunde
        XCTAssertEqual(Bib.parse("@misc(k1, title=\"T\")").count, 1)
        XCTAssertTrue(Bib.parse("nothing here").isEmpty)
        XCTAssertEqual(Bib.parse("@misc{k, title = \"a\" # \" b\"}")[0].f("title"), "a b")
    }

    func testBibPeople() {
        let p = Bib.people("Smith, John and Jones, Kate and Ludwig van Beethoven and {Barnes and Noble} and Plato")
        XCTAssertEqual(p.map { $0.last + "|" + $0.first }, ["Smith|John", "Jones|Kate", "van Beethoven|Ludwig", "Barnes and Noble|", "Plato|"])
        let d = Bib.people("Doe, Jr, J. R. R.").first
        XCTAssertEqual(d?.last, "Doe")
        XCTAssertEqual(d?.first, "J. R. R.")
    }

    func testBibStyles() {
        let es = Bib.parse(ctBib)
        let s = es[0]
        XCTAssertEqual(Bib.format(s, "apa"),
                       "Smith, J., & Jones, K. (2020). Deep Learning for Über Cats. *Journal of Machine Learning Research*, *12*(3), 45–67. https://doi.org/10.1000/xyz123")
        XCTAssertEqual(Bib.format(s, "mla"),
                       "Smith, John, and Kate Jones. \"Deep Learning for Über Cats.\" *Journal of Machine Learning Research*, vol. 12, no. 3, 2020, pp. 45–67. https://doi.org/10.1000/xyz123.")
        XCTAssertEqual(Bib.format(s, "chicago"),
                       "Smith, John, and Kate Jones. 2020. \"Deep Learning for Über Cats.\" *Journal of Machine Learning Research* 12 (3): 45–67. https://doi.org/10.1000/xyz123.")
        XCTAssertEqual(Bib.format(s, "ieee", 1),
                       "[1] J. Smith and K. Jones, \"Deep Learning for Über Cats,\" *Journal of Machine Learning Research*, vol. 12, no. 3, pp. 45–67, 2020. doi: 10.1000/xyz123.")
        XCTAssertEqual(Bib.format(es[1], "apa"), "Lee, M.-J. (2019). *A Book About Notes* (2nd ed.). Acme Press.")
        XCTAssertEqual(Bib.format(es[1], "ieee", 2), "[2] M.-J. Lee, *A Book About Notes*. Paris: Acme Press, 2019.")
        XCTAssertTrue(Bib.format(es[2], "apa").hasPrefix("van Beethoven, L., Curie, M., & Lovelace, A. (2021). Proceedings Paper. In *Proc. of Things* (pp. 1–10)."))
        // citări în text
        XCTAssertEqual(Bib.inText(s, "apa"), "(Smith & Jones, 2020)")
        XCTAssertEqual(Bib.inText(s, "mla"), "(Smith and Jones)")
        XCTAssertEqual(Bib.inText(s, "chicago"), "(Smith and Jones 2020)")
        XCTAssertEqual(Bib.inText(s, "ieee", 3), "[3]")
        XCTAssertEqual(Bib.inText(es[2], "apa"), "(van Beethoven et al., 2021)")
        XCTAssertEqual(Bib.inText(es[2], "chicago"), "(van Beethoven, Curie, and Lovelace 2021)")
        XCTAssertEqual(Bib.inText(es[1], "apa"), "(Lee, 2019)")
    }

    func testBibSourcesAndExport() {
        let v = Vault()
        let es = Bib.parse(ctBib)
        for e in es { v.put("Sources/\(e.key).md", Bib.note(e)) }
        let n = v.text("Sources/smith2020.md") ?? ""
        XCTAssertTrue(n.hasPrefix("---\ncitekey: smith2020\nentrytype: article\nauthor: \"Smith, John and Jones, Kate\"\nyear: 2020\n"))
        XCTAssertTrue(n.contains("\ntags: [source]\n---\n\n# Deep Learning for Über Cats"))
        let src = Bib.sources(v)
        let order = ["smith2020", "lee2019", "van2021"]
        XCTAssertEqual(src.keys.sorted { (a: String, b: String) -> Bool in (order.firstIndex(of: a) ?? -1) < (order.firstIndex(of: b) ?? -1) }, order)
        guard let back = src["smith2020"]?.1 else { return XCTFail("smith2020") }
        XCTAssertEqual(back.type, "article")
        XCTAssertEqual(back.f("author"), "Smith, John and Jones, Kate")
        XCTAssertEqual(back.f("volume"), "12")
        XCTAssertEqual(back.f("pages"), "45–67")
        XCTAssertEqual(back.f("doi"), "10.1000/xyz123")
        XCTAssertEqual(Bib.format(back, "apa"), Bib.format(es[0], "apa"))
        // listă și .bib
        guard case .t(_, let rows, _) = Bib.listReport(v).blocks[0] else { return XCTFail("tabelul de surse") }
        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(rows[0][0], "lee2019")
        let out = Bib.toBib([BibEntry(type: "misc", key: "k", fields: [("title", "R&D 50%"), ("year", "2020")])])
        XCTAssertEqual(out, "@misc{k,\n  title = {R\\&D 50\\%},\n  year = {2020},\n}\n")
        XCTAssertEqual(Bib.parse(out)[0].key, "k")
    }
}
