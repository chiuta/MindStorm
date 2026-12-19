import XCTest
@testable import MindStorm

// Oglinda lui app/src/test/java/tf/trom/mindstorm/OpsTest.kt, fără testele de analiză (health, graphAnalysis, similar, stats, goals).
// Testele sunt pe trei fișiere (OpsTests, OpsTests2, OpsTests3); ajutoarele comune sunt aici. Comenzile rulează printr-un registru local
// (CmdOps.add), cu aceleași verificări ca Commands.run.

let opsToday = "2026-12-19"

let opsReg: [Cmd] = {
    var l: [Cmd] = []
    CmdOps.add(&l)
    return l
}()

func opsRun(_ v: Vault, _ id: String, _ args: [String: String] = [:], path: String? = nil, text: String? = nil, s: Int = 0, e: Int? = nil) -> Out {
    guard let c = opsReg.first(where: { $0.id == id }) else { return .fail("?") }
    let t: String = text ?? (path.flatMap { v.text($0) } ?? "")
    let ctx = Ctx(vault: v, path: path, text: t, s: s, e: e ?? s, today: opsToday, time: "10:30", lang: "en", opts: Options())
    if c.needsNote && path == nil { return .fail("?") }
    if c.needsNote && (ctx.s < 0 || ctx.e < ctx.s || ctx.e > ctx.text.count) { return .fail("?") }
    return c.run(ctx, args)
}

struct OpsPut {
    var write: [(String, String)]
    var delete: [String]
    var rename: [(String, String)]
    var open: String?
    var msg: String?
}

func opsPut(_ o: Out) -> OpsPut? {
    if case .put(let w, let d, let r, let op, let m, _) = o { return OpsPut(write: w, delete: d, rename: r, open: op, msg: m) }
    return nil
}

func opsEdit(_ o: Out) -> (text: String, s: Int, e: Int)? {
    if case .edit(let t, let s, let e) = o { return (t, s, e) }
    return nil
}

func opsFail(_ o: Out) -> Bool { if case .fail = o { return true }; return false }
func opsMsg(_ o: Out) -> Bool { if case .msg = o { return true }; return false }
func opsReport(_ o: Out) -> VReport? { if case .show(let r) = o { return r }; return nil }

/// Aplică un rezultat de tip Put ca VaultRepo: redenumiri, scrieri, ștergeri.
func opsApply(_ v: Vault, _ o: Out, file: StaticString = #filePath, line: UInt = #line) {
    guard let p = opsPut(o) else { XCTFail("expected Put, got \(o)", file: file, line: line); return }
    for (a, b) in p.rename { v.rename(a, b) }
    for (path, t) in p.write { v.put(path, t) }
    for path in p.delete { v.remove(path) }
}

/// Poziția (în caractere) a primei apariții a lui `needle` în `t`.
func opsIdx(_ t: String, _ needle: String) -> Int { KU.indexOf(Array(t), Array(needle)) }

final class OpsTests: XCTestCase {
    func testTagRename() {
        let t = "---\ntags: [project/alpha, x]\n---\n# Title #notatag\n\nText #project/alpha and #project/alpha/sub and #projectile `#project/alpha`\n"
        let r = TagOps.rename(t, "project/alpha", "work")
        XCTAssertTrue(r.contains("tags: [work, x]"))
        XCTAssertTrue(r.contains("Text #work and #work/sub and #projectile `#project/alpha`"))
        XCTAssertTrue(r.contains("# Title #notatag"))
        let gone = TagOps.rename("a #foo b #foo/x c\n#foo\nkeep", "foo", "")
        XCTAssertEqual("a b c\n\nkeep", gone)
        XCTAssertEqual("x", TagOps.norm(" #x/ "))
        XCTAssertEqual("---\ntags: [a]\n---\nbody", TagOps.rename("---\ntags: [a, b]\n---\nbody", "b", ""))
        XCTAssertEqual("body", TagOps.rename("---\ntags: [b]\n---\nbody", "b", ""))
        XCTAssertEqual("---\ntags: [x]\n---\nbody", TagOps.add("body", "x"))
        XCTAssertEqual(TagOps.add("---\ntags: [x]\n---\nbody", "X"), "---\ntags: [x]\n---\nbody")
    }

    func testTagCommands() {
        let v = Vault()
        v.put("A.md", "one #old and #old/two\n")
        v.put("B.md", "---\ntags: [old, keep]\n---\ntext\n")
        v.put("C.md", "none\n")
        opsApply(v, opsRun(v, "tag_rename", ["from": "#old", "to": "new"]))
        XCTAssertEqual("one #new and #new/two\n", v.text("A.md"))
        XCTAssertTrue(v.text("B.md")!.contains("tags: [new, keep]"))
        opsApply(v, opsRun(v, "tag_add", ["tag": "added", "scope": "#keep"]))
        XCTAssertTrue(v.text("B.md")!.contains("added"))
        XCTAssertEqual("none\n", v.text("C.md"))
        opsApply(v, opsRun(v, "tag_merge", ["tags": "new, keep", "into": "all"]))
        let all = v.withTag("all")
        XCTAssertTrue(all.contains("A.md") && all.contains("B.md"))
        XCTAssertTrue(v.withTag("new").isEmpty)
        opsApply(v, opsRun(v, "tag_remove", ["tag": "all"]))
        XCTAssertTrue(v.withTag("all").isEmpty)
        XCTAssertTrue(opsFail(opsRun(v, "tag_rename", ["from": ""])))
        XCTAssertTrue(opsMsg(opsRun(v, "tag_remove", ["tag": "zzz"])))
        let r = opsReport(opsRun(v, "tags_report"))
        XCTAssertFalse(r?.blocks.isEmpty ?? true)
    }

    func testTagPane() {
        let v = Vault()
        v.put("A.md", "#a/b #a/c #z\n"); v.put("B.md", "#a/b\n")
        guard let r = opsReport(opsRun(v, "tags_report")), case .l(let items) = r.blocks[1] else { return XCTFail("expected report") }
        XCTAssertEqual(["#a", "#b", "#c", "#z"], items.map { OT.trimC($0.text, "\u{2003}") })
        XCTAssertEqual("2", items[0].sub)
        XCTAssertEqual("a/b", items[1].act?.args["tag"])
        guard let n = opsReport(opsRun(v, "tag_notes", ["tag": "a/b"])), case .l(let ni) = n.blocks[1] else { return XCTFail("expected report") }
        XCTAssertEqual(["A.md", "B.md"], ni.map { $0.path ?? "" })
        guard let cloud = opsReport(opsRun(v, "tag_cloud")), case .t(_, let rows, _) = cloud.blocks[0] else { return XCTFail("expected report") }
        XCTAssertEqual("#a", rows[0][0])
        XCTAssertEqual("2", rows[0][1])
    }

    func testAutoLink() {
        let v = Vault()
        v.put("Alpha.md", "---\naliases: [Alfa]\n---\n# Alpha\n")
        v.put("Beta Note.md", "# Beta Note\n")
        v.put("Dir/Gamma.md", "x"); v.put("Other/Gamma.md", "y")
        let names = AutoLink.names(v, v.paths)
        let t = "# Alpha heading\nAlpha is here, alpha again, and Alfa too.\nSee [[Alpha]] and `Alpha` and https://x.com/Alpha and #Alpha tag.\nBeta Note and Beta Notes. Gamma.\n"
        let first = AutoLink.link(t, names, true)
        XCTAssertEqual("# Alpha heading\n[[Alpha]] is here, alpha again, and [[Alpha|Alfa]] too.\nSee [[Alpha]] and `Alpha` and https://x.com/Alpha and #Alpha tag.\n[[Beta Note]] and Beta Notes. Gamma.\n", first)
        let all = AutoLink.link(t, names, false)
        XCTAssertTrue(all.contains("[[Alpha]] is here, [[Alpha|alpha]] again"))
        XCTAssertTrue(all.contains("[[Beta Note]] and Beta Notes."))
        XCTAssertEqual(t, AutoLink.link(t, names, true, skipNames: ["alpha", "alfa", "beta note", "gamma"]))
        XCTAssertEqual("Dir/Gamma", AutoLink.target(v, "Dir/Gamma.md"))
        XCTAssertEqual("Alpha", AutoLink.target(v, "Alpha.md"))

        v.put("N1.md", "I read about Beta Note yesterday; Beta Note again.\n")
        v.put("N2.md", "already [[Beta Note]] and nothing\n")
        v.put("N3.md", "---\ntitle: Beta Note\n---\n# Beta Note\n")
        let o = opsRun(v, "link_mentions", ["which": "first"], path: "Beta Note.md")
        opsApply(v, o)
        XCTAssertEqual("I read about [[Beta Note]] yesterday; Beta Note again.\n", v.text("N1.md"))
        XCTAssertEqual("already [[Beta Note]] and nothing\n", v.text("N2.md"))
        XCTAssertEqual("---\ntitle: Beta Note\n---\n# Beta Note\n", v.text("N3.md"))

        let e = opsRun(v, "autolink", ["which": "all"], path: "N4.md", text: "Alpha and Beta Note", s: 0, e: 5)
        XCTAssertEqual("[[Alpha]] and Beta Note", opsEdit(e)?.text)
    }

    func testStripLinks() {
        let s = Links.strip("a [[Foo]] b [[Foo|bar]] c [[Foo#H]] d ![[Foo]] e [[Other]]", ["foo"])
        XCTAssertEqual("a Foo b bar c Foo d  e [[Other]]", s)
        XCTAssertEqual("![[Foo]]", Links.strip("![[Foo]]", ["foo"], dropEmbeds: false))
    }

    func testSectionsHelpers() {
        let t = "# A\n## B\nx\n```\n# not\n```\n## C\n"
        let r = Sections.range(t, 1)
        XCTAssertEqual(1, r?.0)
        XCTAssertEqual(6, r?.1)
        XCTAssertEqual(1, Sections.at(t, 3))
        XCTAssertNil(Sections.at("no heading\n", 0))
        XCTAssertEqual(["# x", "## y", "text"], Sections.promote(["### x", "#### y", "text"]))
        XCTAssertEqual("[[N]]", Sections.leave("link", "N"))
        XCTAssertEqual("", Sections.leave("none", "N"))
        XCTAssertEqual("a b c", RX(#"\s+"#).replace(Names.file("a/b:c")) { _ in " " })
        XCTAssertEqual("Untitled", Names.file("///"))
    }
}
