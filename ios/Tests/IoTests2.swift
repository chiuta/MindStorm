import XCTest
@testable import MindStorm

// Oglinda părților din IoTest.kt care rulează comenzile CmdIo (2/2): exportCommands() și registry().
// Adaptări (Java → Swift): `ZipInputStream` → `RT.unzip`, `DocumentBuilderFactory.parse` → `RT.xml` (XMLParser), `JSONArray` → `JSONSerialization`;
// ultima linie din exportCommands() (`run("export_html", ctx(v, null)).let { true }`) verifică aici că apelul fără notă deschisă dă tot un fișier.
final class IoTests2: XCTestCase {
    func testExportCommands() throws {
        let v = Vault()
        v.put("Notes/A.md", "---\nstatus: open\ndate: 2026-12-24\nend: 2026-12-26\ncost: 5\n---\n# A\n\nSee [[B]]\n- [ ] pay 📅 2026-12-30\n")
        v.put("Notes/B.md", "---\nstatus: \"x,y\"\ncost: 7\n---\n# B\n\nback [[A]]\n")
        v.put("Other.md", "# O\n")
        let c = ioCtx(v, "Notes/A.md")
        let h = ioShare(ioRun("export_html", c))
        XCTAssertEqual("A.html", h.name); XCTAssertEqual("text/html", h.mime)
        let hs = ioStr(h.bytes); XCTAssertTrue(hs.contains("<span class=\"wl\">B</span>") && hs.hasPrefix("<!doctype html>"), hs)
        XCTAssertEqual("A.docx", ioShare(ioRun("export_docx", c)).name)
        XCTAssertEqual("A.tex", ioShare(ioRun("export_latex", c)).name)
        XCTAssertEqual("A.txt", ioShare(ioRun("export_txt", c)).name)
        XCTAssertEqual("A slides.html", ioShare(ioRun("export_slides", c)).name)
        let site = RT.unzip(ioShare(ioRun("export_site", ioCtx(v), ["scope": "Notes"])).bytes)
        XCTAssertEqual(["index.html", "A.html", "B.html"], site.map { $0.0 })
        XCTAssertTrue((RT.entry(site, "A.html") ?? "").contains("<a class=\"wl\" href=\"B.html\">B</a>") && (RT.entry(site, "B.html") ?? "").contains("Backlinks"))
        let csv = ioShare(ioRun("export_csv", ioCtx(v), ["scope": "Notes", "cols": "file.name, status, cost", "sort": "-cost"]))
        XCTAssertEqual("Notes.csv", csv.name)
        XCTAssertEqual("\u{FEFF}file.name,status,cost\r\nB,\"x,y\",7\r\nA,open,5\r\n", ioStr(csv.bytes))
        let csv2 = ioStr(ioShare(ioRun("export_csv", ioCtx(v), ["scope": "Notes"])).bytes)
        XCTAssertTrue(csv2.unicodeScalars.starts(with: "\u{FEFF}file.path,status,date,end,cost\r\nNotes/A.md,open,2026-12-24,2026-12-26,5\r\n".unicodeScalars), csv2)
        let js = try JSONSerialization.jsonObject(with: ioShare(ioRun("export_json", ioCtx(v), ["scope": "Notes", "text": "no"])).bytes) as? [Any]
        XCTAssertEqual(2, js?.count)
        let ic = ioStr(ioShare(ioRun("export_ics", ioCtx(v), ["scope": "", "tasks": "yes"])).bytes)
        XCTAssertTrue(ic.contains("SUMMARY:A") && ic.contains("DTSTART;VALUE=DATE:20261224") && ic.contains("DTEND;VALUE=DATE:20261227") && ic.contains("SUMMARY:pay") && ic.contains("DUE;VALUE=DATE:20261230"), ic)
        let op = ioShare(ioRun("export_opml", c)); XCTAssertEqual("A.opml", op.name); RT.xml(op.bytes, "opml")
        let md1 = ioShare(ioRun("export_markdown", c, ["props": "no"]))
        XCTAssertEqual("A.md", md1.name); XCTAssertTrue(ioStr(md1.bytes).contains("[B](B.md)"))
        XCTAssertEqual("notes.zip", ioShare(ioRun("export_markdown", ioCtx(v), ["scope": "Notes"])).name)
        let ep = ioShare(ioRun("export_epub", ioCtx(v), ["scope": "Notes", "title": "My Book", "author": "Me"]))
        XCTAssertEqual("My Book.epub", ep.name); XCTAssertEqual("mimetype", RT.unzip(ep.bytes).first?.0)
        let ep2 = RT.unzip(ioShare(ioRun("export_epub", c, ["scope": "links"])).bytes).map { $0.0 }
        XCTAssertTrue(ep2.contains("OEBPS/ch001.xhtml") && !ep2.contains("OEBPS/ch002.xhtml"), "\(ep2)")
        v.put("Index.md", "# Index\n\n[[Notes/B]]\n[[A]]\n")
        let idx = ioCtx(v, "Index.md")
        let cp = ioPut(ioRun("compile_draft", idx, ["titles": "yes", "shift": "0", "sep": "rule", "folder": "Out"]))
        XCTAssertEqual("Out/Index.md", cp.write[0].0); XCTAssertEqual("@m_compiled|2", cp.msg)
        let ct = cp.write[0].1
        XCTAssertTrue(ct.contains("# B\n") && ct.range(of: "# B")!.lowerBound < ct.range(of: "# A")!.lowerBound, ct)
        XCTAssertEqual("Vault.html", ioShare(ioRun("export_html", ioCtx(v, nil))).name)
    }

    func testRegistry() {
        let io = Opts.all.filter { $0.group == "io" }
        XCTAssertEqual(30, io.count)
        let ioIds = Set(io.map { $0.id })
        let ids = Commands.all.filter { ioIds.contains($0.opt) }
        XCTAssertEqual(30, ids.count)
        for o in io { XCTAssertTrue(Commands.all.contains { $0.opt == o.id }, o.id) }
        XCTAssertEqual(Commands.all.count, Set(Commands.all.map { $0.id }).count)
        // aceleași 30 de id-uri, în ordinea din CmdIo.kt, unul după altul și între CmdViews (type_fix) și CmdSafety (hist_list)
        XCTAssertEqual(ids.map { $0.id }, IoTests2.ioCommands)
        let all = Commands.all.map { $0.id }
        let first = all.firstIndex(of: "import_enex")!
        XCTAssertEqual(Array(all[first..<(first + 30)]), IoTests2.ioCommands)
        XCTAssertEqual("type_fix", all[first - 1]); XCTAssertEqual("hist_list", all[first + 30])
    }

    /// Parametrii (cheie, implicit, alegeri), opțiunea și needsNote ale celor 30 de comenzi, ca în CmdIo.kt (extrase din Kotlin).
    func testIoParams() {
        let ctx = ioCtx(Vault(), nil)
        XCTAssertEqual(IoTests2.ioCommands.count, IoTests2.ioParams.count)
        for (id, want) in zip(IoTests2.ioCommands, IoTests2.ioParams) {
            let c = Commands.find(id)!
            let ps = c.params(ctx).map { $0.key + "=" + $0.def + "[" + $0.choices.joined(separator: ",") + "]" }.joined(separator: ";")
            XCTAssertEqual(c.opt + "|" + (c.needsNote ? "true" : "false") + "|" + ps, want, id)
        }
    }

    static let ioParams: [String] = [
        "imp_enex|false|folder=Evernote[]", "imp_opml|false|folder=Outlines[];mode=list[list,headings,notes]",
        "imp_csv|false|folder=Imported[];mode=notes[notes,table];title=[];body=[];name=Table[]", "imp_html|false|folder=Clippings[];name=[]",
        "imp_keep|false|folder=Keep[];trashed=no[no,yes]", "imp_todotxt|false|target=Todo[]", "imp_ics|false|folder=Events[];mode=notes[notes,list,tasks];target=Calendar[]",
        "imp_vcard|false|folder=People[]", "imp_bookmarks|false|folder=Bookmarks[];mode=list[list,notes]", "imp_dayone|false|",
        "fix_notion|false|scope=[]", "fix_roam|false|scope=[];dates=yes[yes,no]", "fix_logseq|false|scope=[];dates=yes[yes,no]", "fix_joplin|false|scope=[]",
        "fix_bear|false|scope=[]", "fix_zettlr|false|scope=[]", "fix_foam|false|scope=[]",
        "exp_opml|false|scope=[]", "exp_html|true|", "exp_site|false|scope=[]", "exp_slides|true|", "exp_docx|true|", "exp_epub|false|scope=[];title=[];author=[]", "exp_latex|true|",
        "exp_csv|false|scope=[];cols=[];filter=[];sort=[];delim=comma[comma,semicolon,tab]", "exp_json|false|scope=[];text=yes[yes,no]",
        "exp_ics|false|scope=[];date=date[];end=end[];tasks=yes[yes,no]", "exp_txt|true|", "exp_markdown|false|scope=[];props=yes[yes,no]",
        "compile|true|titles=yes[yes,no];shift=0[0,1,2,3];sep=rule[none,rule,pagebreak];folder=Compiled[]",
    ]

    static let ioCommands: [String] = [
        "import_enex", "import_opml", "import_csv", "import_html", "import_keep", "import_todotxt", "import_ics", "import_vcard", "import_bookmarks", "import_dayone",
        "fix_notion", "fix_roam", "fix_logseq", "fix_joplin", "fix_bear", "fix_zettlr", "fix_foam",
        "export_opml", "export_html", "export_site", "export_slides", "export_docx", "export_epub", "export_latex", "export_csv", "export_json", "export_ics", "export_txt", "export_markdown",
        "compile_draft",
    ]
}
