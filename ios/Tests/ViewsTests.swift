import XCTest
@testable import MindStorm

/// Oglinda testelor din ViewsTest.kt: câmpuri, formule, agregări (aici), vederi (ViewsTests2), vederi salvate/instantanee/relații/câmpuri (ViewsTests3),
/// kanban/tipuri/calcul/registru (ViewsTests4). Toate sunt în aceeași clasă (extensii).
final class ViewsTests: XCTestCase {
    let today = "2026-12-19"
    let base = ["scope": "#project"]

    func vault() -> Vault {
        let v = Vault()
        v.put("Projects/Alpha.md", "---\ntags: [project]\nstatus: doing\ncost: 100\nstart: 2026-01-10\nend: 2026-03-05\ndue: 2026-12-24\nclient: \"[[Acme]]\"\n---\n# Alpha\n\nFirst paragraph of alpha.\n")
        v.put("Projects/Beta.md", "---\ntags: [project]\nstatus: todo\ncost: 250\nstart: 2026-02-01\nend: 2026-02-20\ndue: 2026-12-19\nclient: [[Acme]]\n---\n# Beta\n")
        v.put("Projects/Gamma.md", "---\ntags: [project]\nstatus: done\ncost: 50.5\nstart: 2026-03-01\ndue: 2026-12-30\nclient: \"[[Zed]]\"\n---\n# Gamma\nrating:: 4\n")
        v.put("Acme.md", "# Acme\n\nsector:: [[Tech]], retail\n")
        v.put("Zed.md", "---\nsize: 5\n---\n# Zed\n")
        v.put("Tasks/T1.md", "---\nproject: \"[[Alpha]]\"\nhours: 3\n---\n# T1\n")
        v.put("Tasks/T2.md", "---\nproject: \"[[Alpha]]\"\nhours: 4.5\n---\n# T2\n")
        return v
    }

    func ctx(_ v: Vault, _ path: String? = nil, _ text: String? = nil, _ s: Int = 0, _ e: Int? = nil) -> Ctx {
        Ctx(vault: v, path: path, text: text ?? (path.flatMap { v.text($0) } ?? ""), s: s, e: e ?? s, today: today, time: "10:30", lang: "en", opts: Options())
    }

    func run(_ v: Vault, _ id: String, _ args: [String: String] = [:], path: String? = nil, text: String? = nil, s: Int = 0, e: Int? = nil) -> Out {
        Commands.run(id, ctx(v, path, text, s, e), args)
    }

    /// Aplică un rezultat de tip Put ca VaultRepo: redenumiri, scrieri, ștergeri.
    func apply(_ v: Vault, _ o: Out) {
        guard case .put(let write, let delete, let rename, _, _, _) = o else { return XCTFail("expected Put, got \(o)") }
        for (a, b) in rename { v.rename(a, b) }
        for (p, t) in write { v.put(p, t) }
        for p in delete { v.remove(p) }
    }

    func put(_ o: Out) -> (write: [(String, String)], delete: [String], open: String?, msg: String?, then: Act?)? {
        guard case .put(let w, let d, _, let op, let m, let th) = o else { return nil }
        return (w, d, op, m, th)
    }

    func report(_ o: Out) -> VReport {
        if case .show(let r) = o { return r }
        XCTFail("expected Show, got \(o)")
        return VReport(title: "", blocks: [])
    }

    func edit(_ o: Out) -> (text: String, s: Int, e: Int) {
        if case .edit(let t, let s, let e) = o { return (t, s, e) }
        XCTFail("expected Edit, got \(o)")
        return ("", 0, 0)
    }

    func isFail(_ o: Out) -> Bool { if case .fail = o { return true }; return false }
    func isMsg(_ o: Out) -> Bool { if case .msg = o { return true }; return false }
    func failText(_ o: Out) -> String { if case .fail(let t) = o { return t }; return "" }

    func f(_ src: String, _ path: String = "Projects/Alpha.md", _ v: Vault? = nil) throws -> FV {
        let env = Env(v ?? vault(), today)
        env.path = path
        return try Formula.run(src, env)
    }

    func L(_ xs: String...) -> FV { .l(xs.map { FV.s($0) }) }

    func table(_ r: VReport) -> (cols: [String], rows: [[String]], paths: [String?]) {
        for b in r.blocks { if case .t(let c, let rows, let p) = b { return (c, rows, p) } }
        XCTFail("no table block")
        return ([], [], [])
    }

    func heads(_ r: VReport) -> [String] { r.blocks.compactMap { if case .h(let t) = $0 { return t }; return nil } }
    func lists(_ r: VReport) -> [[RItem]] { r.blocks.compactMap { if case .l(let i) = $0 { return i }; return nil } }
    func boards(_ r: VReport) -> [[(String, [RItem])]] { r.blocks.compactMap { if case .board(let c) = $0 { return c }; return nil } }
    func mono(_ b: RB) -> String { if case .mono(let t) = b { return t }; XCTFail("expected Mono"); return "" }
    func items(_ b: RB) -> [RItem] { if case .l(let i) = b { return i }; XCTFail("expected L"); return [] }
    func with(_ d: [String: String]) -> [String: String] { base.merging(d) { _, n in n } }

    // ------------------------------------------------------------------ câmpuri

    func testFields() throws {
        let v = vault()
        let acme = Fields.all(v, "Acme.md")
        XCTAssertEqual(acme["sector"], L("[[Tech]]", "retail"))
        XCTAssertEqual(Fields.get(v, "Projects/Gamma.md", "rating"), .n(4))
        XCTAssertEqual(Fields.get(v, "Projects/Alpha.md", "STATUS"), .s("doing"))
        XCTAssertEqual(Fields.get(v, "Projects/Alpha.md", "file.name"), .s("Alpha"))
        XCTAssertEqual(Fields.get(v, "Projects/Alpha.md", "file.folder"), .s("Projects"))
        XCTAssertEqual(Fields.get(v, "Projects/Alpha.md", "file.tags"), L("project"))
        XCTAssertEqual(Fields.links(v, Fields.get(v, "Tasks/T1.md", "project"), "Tasks/T1.md"), ["Projects/Alpha.md"])
        // legătură scrisă fără ghilimele în front matter
        XCTAssertEqual(v.info("Projects/Beta.md")!.props["client"], PV.s("[[Acme]]"))
        XCTAssertEqual(Fields.links(v, Fields.get(v, "Projects/Beta.md", "client"), "Projects/Beta.md"), ["Acme.md"])
        XCTAssertEqual(Fields.links(v, Fields.get(v, "Projects/Alpha.md", "client"), "Projects/Alpha.md"), ["Acme.md"])
        XCTAssertEqual(Fields.show(.s("[[Acme]]")), "Acme")
        XCTAssertEqual(Fields.show(.s("[[x/Acme|Acme]]")), "Acme")
        XCTAssertEqual(Fields.show(L("a", "b")), "a, b")
        XCTAssertEqual(Fields.show(.n(3)), "3")
        XCTAssertEqual(Fields.show(.n(3.5)), "3.5")
        // câmpuri între paranteze și blocate în cod
        v.put("X.md", "# X\n\nText [mood:: good] and (energy:: 7) here\n\n```\nfake:: no\n```\n- priority:: high\n")
        let x = Fields.all(v, "X.md")
        XCTAssertEqual(x["mood"], .s("good")); XCTAssertEqual(x["energy"], .n(7)); XCTAssertEqual(x["priority"], .s("high")); XCTAssertFalse(x.has("fake"))
        // front matter are prioritate
        v.put("Y.md", "---\nmood: calm\n---\nmood:: loud\n")
        XCTAssertEqual(Fields.all(v, "Y.md")["mood"], .s("calm"))
    }

    // ------------------------------------------------------------------ formule

    func testFormulaBasics() throws {
        XCTAssertEqual(try f("1 + 2 * 3"), .n(7))
        XCTAssertEqual(try f("(1 + 2) * 3"), .n(9))
        XCTAssertEqual(try f("2 ^ 3 ^ 2"), .n(512))
        XCTAssertEqual(try f("-2 ^ 2"), .n(-4))
        XCTAssertEqual(try f("7 % 3"), .n(1))
        XCTAssertEqual(try f("-1 % 3"), .n(2))
        XCTAssertEqual(try f("1 / 0"), .null)
        XCTAssertEqual(try f("\"a\" + 'b'"), .s("ab"))
        XCTAssertEqual(try f("\"n=\" + 5"), .s("n=5"))
        XCTAssertEqual(try f("\"5\" + 3"), .n(8))
        XCTAssertEqual(try f("cost * 2"), .n(200))
        XCTAssertEqual(try f("cost + nothing"), .n(100))
        XCTAssertEqual(try f("nothing + nothing"), .null)
        XCTAssertEqual(try f("status == \"DOING\""), .b(true))
        XCTAssertEqual(try f("status = 'doing' and cost >= 100"), .b(true))
        XCTAssertEqual(try f("status != \"doing\" or not (cost > 50)"), .b(false))
        XCTAssertEqual(try f("if(cost > 99, \"big\", \"small\")"), .s("big"))
        XCTAssertEqual(try f("if(cost > 999, \"big\", \"small\")"), .s("small"))
        XCTAssertEqual(try f("coalesce(nothing, \"\", \"x\")"), .s("x"))
        XCTAssertEqual(try f("empty(nothing)"), .b(true))
        XCTAssertEqual(try f("empty(status)"), .b(false))
        XCTAssertEqual(try f("{cost} / 50"), .n(2))
        XCTAssertEqual(try f("type(5)"), .s("number")); XCTAssertEqual(try f("type(\"2026-01-01\")"), .s("date"))
        XCTAssertEqual(try f("type([1])"), .s("list")); XCTAssertEqual(try f("type(nothing)"), .s("empty"))
    }

    func testFormulaFunctions() throws {
        XCTAssertEqual(try f("length(\"héllo\")"), .n(5))
        XCTAssertEqual(try f("upper(\"abc\")"), .s("ABC"))
        XCTAssertEqual(try f("replace(\"a-b\", \"-\", \"+\")"), .s("a+b"))
        XCTAssertEqual(try f("substring(\"hello\", 1, 3)"), .s("el"))
        XCTAssertEqual(try f("join([\"a\", \"b\"], \"+\")"), .s("a+b"))
        XCTAssertEqual(try f("sum([1, 2, 3])"), .n(6))
        XCTAssertEqual(try f("avg(1, 2, 3)"), .n(2))
        XCTAssertEqual(try f("max(1, 3, 2)"), .n(3))
        XCTAssertEqual(try f("min([3, 1, 2])"), .n(1))
        XCTAssertEqual(try f("round(2.567, 2)"), .n(2.57))
        XCTAssertEqual(try f("round(2.5)"), .n(3))
        XCTAssertEqual(try f("floor(2.9)"), .n(2)); XCTAssertEqual(try f("ceil(2.1)"), .n(3)); XCTAssertEqual(try f("abs(-3)"), .n(3)); XCTAssertEqual(try f("sqrt(16)"), .n(4))
        XCTAssertEqual(try f("format(3.14159, 2)"), .s("3.14"))
        XCTAssertEqual(try f("padStart(\"7\", 3, \"0\")"), .s("007"))
        XCTAssertEqual(try f("sort([\"b\", \"a\"])"), L("a", "b"))
        if case .l(let u) = try f("unique([1, 1, 2])") { XCTAssertEqual(u.count, 2) } else { XCTFail("unique is not a list") }
        XCTAssertEqual(try f("last([\"a\", \"b\"])"), .s("b")); XCTAssertEqual(try f("first([\"a\", \"b\"])"), .s("a")); XCTAssertEqual(try f("at([\"a\", \"b\"], -1)"), .s("b"))
        XCTAssertEqual(try f("contains([\"a\", \"b\"], \"B\")"), .b(true)); XCTAssertEqual(try f("contains(\"Hello\", \"ell\")"), .b(true))
        XCTAssertEqual(try f("test(\"abc123\", \"[0-9]+\")"), .b(true))
        XCTAssertEqual(try f("regexReplace(\"abc123\", \"[0-9]+\", \"#\")"), .s("abc#"))
        XCTAssertEqual(try f("split(\"a,b\", \",\")"), L("a", "b"))
        XCTAssertEqual(try f("capitalize(\"hello\")"), .s("Hello"))
        XCTAssertEqual(try f("contains(file.tags, \"project\")"), .b(true))
        XCTAssertEqual(try f("link(\"Zed\")"), .s("[[Zed]]"))
    }

    func testFormulaDates() throws {
        XCTAssertEqual(try f("dateBetween(due, today(), \"days\")"), .n(5))
        XCTAssertEqual(try f("due - today()"), .n(5))
        XCTAssertEqual(try f("today() + 3"), .s("2026-12-22"))
        XCTAssertEqual(try f("today() - 3"), .s("2026-12-16"))
        XCTAssertEqual(try f("dateAdd(\"2026-01-31\", 1, \"month\")"), .s("2026-02-28"))
        XCTAssertEqual(try f("dateAdd(today(), 1, \"year\")"), .s("2027-12-19"))
        XCTAssertEqual(try f("dateAdd(today(), 1, \"week\")"), .s("2026-12-26"))
        XCTAssertEqual(try f("year(due)"), .n(2026)); XCTAssertEqual(try f("month(due)"), .n(12)); XCTAssertEqual(try f("day(due)"), .n(24))
        XCTAssertEqual(try f("weekday(due)"), .n(4)) // 24 dec 2026 e joi
        XCTAssertEqual(try f("quarter(due)"), .n(4))
        XCTAssertEqual(try f("dateBetween(\"2026-12-19\", \"2026-01-19\", \"months\")"), .n(11))
        XCTAssertEqual(try f("dateBetween(\"2027-01-19\", \"2026-01-19\", \"years\")"), .n(1))
        XCTAssertEqual(try f("startOf(\"2026-12-24\", \"week\")"), .s("2026-12-21"))
        XCTAssertEqual(try f("endOf(today(), \"month\")"), .s("2026-12-31"))
        XCTAssertEqual(try f("formatDate(due, \"YYYY/MM/DD\")"), .s("2026/12/24"))
        XCTAssertEqual(try f("due > today()"), .b(true))
        XCTAssertEqual(try f("date(\"tomorrow\")"), .s("2026-12-20"))
        XCTAssertEqual(try f("date(\"not a date\")"), .null)
    }

    func testFormulaRelations() throws {
        let v = vault()
        XCTAssertEqual(try f("rel(\"client\")", "Projects/Alpha.md", v), L("Acme"))
        XCTAssertEqual(try f("rollup(\"client\", \"size\", \"sum\")", "Projects/Gamma.md", v), .n(5))
        XCTAssertEqual(try f("rollup(\"client\", \"size\", \"sum\")", "Projects/Alpha.md", v), .n(0))
        XCTAssertEqual(try f("rollup(\"<project\", \"hours\", \"sum\")", "Projects/Alpha.md", v), .n(7.5))
        XCTAssertEqual(try f("rollup(\"<project\", \"hours\", \"count\")", "Projects/Alpha.md", v), .n(2))
        XCTAssertEqual(try f("rollup(\"<project\", \"hours\", \"avg\")", "Projects/Alpha.md", v), .n(3.75))
        XCTAssertEqual(try f("reverse_rel(\"project\")", "Projects/Alpha.md", v), L("T1", "T2"))
        XCTAssertEqual(try f("rel(\"project\")", "Tasks/T1.md", v), L("Alpha"))
    }

    func testFormulaErrors() throws {
        for bad in ["1 +", "nope(1)", "\"abc", "(1", "1 2", "if(1)", "@"] {
            XCTAssertThrowsError(try Formula.run(bad, Env(vault(), today)), "should fail: \(bad)") { XCTAssertTrue($0 is FormulaError) }
        }
        XCTAssertThrowsError(try Formula.parse("")) { XCTAssertTrue($0 is FormulaError) }
        XCTAssertThrowsError(try Agg.apply("nope", [.n(1)])) { XCTAssertTrue($0 is FormulaError) }
    }

    func testAggregates() throws {
        let l: [FV] = [.n(3), .s("5"), .null, .s(""), .n(3), .s("2026-01-02"), .s("2026-01-01")]
        XCTAssertEqual(try Agg.apply("count", l), .n(7))
        XCTAssertEqual(try Agg.apply("filled", l), .n(5))
        XCTAssertEqual(try Agg.apply("empty", l), .n(2))
        XCTAssertEqual(try Agg.apply("unique", l), .n(4))
        XCTAssertEqual(try Agg.apply("sum", l), .n(11))
        XCTAssertEqual(try Agg.apply("median", [.n(1), .n(3), .n(9)]), .n(3))
        XCTAssertEqual(try Agg.apply("median", [.n(1), .n(3)]), .n(2))
        XCTAssertEqual(try Agg.apply("range", [.n(1), .n(9)]), .n(8))
        XCTAssertEqual(try Agg.apply("earliest", l), .s("2026-01-01")); XCTAssertEqual(try Agg.apply("latest", l), .s("2026-01-02"))
        XCTAssertEqual(try Agg.apply("mode", l), .n(3))
        XCTAssertEqual(try Agg.apply("percent_checked", [.b(true), .b(false)]), .n(50))
        XCTAssertEqual(try Agg.apply("checked", [.b(true), .s("true"), .b(false)]), .n(2))
        XCTAssertEqual(try Agg.apply("avg", [.s("x")]), .null)
    }
}
