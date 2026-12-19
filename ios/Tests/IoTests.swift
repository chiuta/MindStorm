import XCTest
@testable import MindStorm

// Oglinda părților din IoTest.kt care rulează comenzile CmdIo prin `run("…")` (1/2): `import_enex` din enex(), `fix_notion` din fixNotion()
// și importCommands(). exportCommands() și registry() sunt în IoTests2.swift. Ajutoarele au prefixul „io”.
// Adaptare: `Commands.find(id)!!.run(c, mapOf(...))` din Kotlin = `ioRun(id, c, [...])`; `Out.Put`/`Out.Share` se extrag cu `ioPut`/`ioShare`.

let ioToday = "2026-12-19"

func ioCtx(_ v: Vault = Vault(), _ path: String? = nil, text: String? = nil, clip: String = "") -> Ctx {
    Ctx(vault: v, path: path, text: text ?? (path.flatMap { v.text($0) } ?? ""), s: 0, e: 0, today: ioToday, time: "10:00", lang: "en", opts: Options(), clip: clip)
}

func ioRun(_ id: String, _ c: Ctx, _ kv: [String: String] = [:]) -> Out { Commands.find(id)!.run(c, kv) }

struct IoPut {
    var write: [(String, String)] = []
    var delete: [String] = []
    var rename: [(String, String)] = []
    var open: String? = nil
    var msg: String? = nil
}

func ioPut(_ o: Out, file: StaticString = #filePath, line: UInt = #line) -> IoPut {
    if case .put(let w, let d, let r, let op, let m, _) = o { return IoPut(write: w, delete: d, rename: r, open: op, msg: m) }
    XCTFail("got \(o)", file: file, line: line)
    return IoPut()
}

func ioShare(_ o: Out, file: StaticString = #filePath, line: UInt = #line) -> (name: String, bytes: Data, mime: String) {
    if case .share(let n, let b, let m) = o { return (n, b, m) }
    XCTFail("got \(o)", file: file, line: line)
    return ("", Data(), "")
}

func ioIsFail(_ o: Out) -> Bool { if case .fail = o { return true }; return false }

/// `String(bytes)` din Kotlin (UTF-8); marcajul U+FEFF rămâne în șir.
func ioStr(_ d: Data) -> String { String(decoding: d, as: UTF8.self) }

final class IoTests: XCTestCase {
    // ---------------------------------------------------------------- enex (comanda)

    func testEnexCommand() {
        let sp = "\n            "
        let x = #"<?xml version="1.0"?><en-export><note><title>Shopping</title><content><![CDATA[<?xml version="1.0"?><!DOCTYPE en-note SYSTEM "x.dtd"><en-note><div>Buy:</div><div><en-todo checked="true"/>milk</div><div><en-todo/>eggs</div><en-media hash="abc" type="image/png"/></en-note>]]></content>"# + sp
            + #"<created>20240115T103000Z</created><updated>20240116T080000Z</updated><tag>home</tag><tag>to do</tag><note-attributes><source-url>https://e.org</source-url></note-attributes><resource><data>AAAA</data></resource></note>"# + sp
            + #"<note><title>Second</title><content><![CDATA[<en-note>text &amp; more</en-note>]]></content></note></en-export>"#
        let c = ioCtx(clip: x)
        let o = ioPut(ioRun("import_enex", c, ["folder": "Evernote"]))
        XCTAssertEqual(["Evernote/Shopping.md", "Evernote/Second.md"], o.write.map { $0.0 })
        XCTAssertEqual("@m_imported|2", o.msg)
        XCTAssertTrue(ioIsFail(ioRun("import_enex", ioCtx(), ["folder": "x"])))
    }

    // ---------------------------------------------------------------- reparatoare (comanda)

    func testFixNotionCommand() {
        let id1 = String(repeating: "a", count: 32), id2 = String(repeating: "b", count: 32)
        let v = Vault()
        v.put("Projects \(id1)/Plan \(id2).md", "# Plan\n\nCreated: December 18, 2024 10:30 AM\nTags: one, two words\nStatus: Done\n\nBody [Home](../Home%20\(id1).md) and [web](https://x.org) and [lost](Lost%20\(id2).md).\n\n<aside>\nNote text\n</aside>\n")
        v.put("Home \(id1).md", "# Home\n\n[Plan](Projects%20\(id1)/Plan%20\(id2).md)\n")
        let o = ioPut(ioRun("fix_notion", ioCtx(v)))
        XCTAssertEqual(2, o.rename.count)
        XCTAssertEqual("@m_fixed|2", o.msg)
    }

    // ---------------------------------------------------------------- comenzi de import

    func testImportCommands() {
        let c = ioCtx(Vault(), clip: "<html><head><title>Page T</title><link rel=\"canonical\" href=\"https://p.org/x\"><meta name=\"author\" content=\"Zed\"></head><body><p>Hi <b>there</b></p></body></html>")
        let o = ioPut(ioRun("import_html", c, ["folder": "Clippings"]))
        XCTAssertEqual("Clippings/Page T.md", o.write[0].0); XCTAssertEqual("Clippings/Page T.md", o.open)
        XCTAssertEqual("---\nsource: \"https://p.org/x\"\nauthor: Zed\nimported: 2026-12-19\n---\n# Page T\n\nHi **there**\n", o.write[0].1)
        let v = Vault(); v.put("Todo.md", "# Todo\n\n- [ ] old\n")
        let t = ioPut(ioRun("import_todotxt", ioCtx(v, clip: "(A) new +p"), ["target": "Todo"]))
        XCTAssertEqual("# Todo\n\n- [ ] old\n- [ ] new #p ⏫\n", t.write[0].1)
        let ics = "BEGIN:VEVENT\nSUMMARY:Party\nDTSTART:20250105T180000\nLOCATION:Home\nEND:VEVENT\nBEGIN:VEVENT\nSUMMARY:Early\nDTSTART:20250101\nEND:VEVENT\nBEGIN:VTODO\nSUMMARY:Do it\nDUE:20250110\nEND:VTODO\n"
        let n = ioPut(ioRun("import_ics", ioCtx(clip: ics), ["folder": "Events", "mode": "notes"]))
        XCTAssertEqual(["Events/2025-01-05 Party.md", "Events/2025-01-01 Early.md"], n.write.map { $0.0 })
        XCTAssertTrue(n.write[0].1.hasPrefix("---\ndate: 2025-01-05\ntime: 18:00\nlocation: Home\n---\n# Party"))
        let li = ioPut(ioRun("import_ics", ioCtx(clip: ics), ["folder": "", "mode": "list", "target": "Cal"]))
        XCTAssertTrue(li.write[0].1.contains("| 2025-01-01 |  | Early |  |\n| 2025-01-05 | 18:00 | Party | Home |"), li.write[0].1)
        let ta = ioPut(ioRun("import_ics", ioCtx(clip: ics), ["mode": "tasks", "target": "Todo"]))
        XCTAssertTrue(ta.write[0].1.contains("- [ ] Do it 📅 2025-01-10"))
        let dv = Vault(); dv.put("Daily/2024-01-15.md", "old\n")
        let d = ioPut(ioRun("import_dayone", ioCtx(dv, clip: #"{"entries":[{"creationDate":"2024-01-15T10:30:00Z","text":"new"}]}"#)))
        XCTAssertEqual("Daily/2024-01-15.md", d.write[0].0); XCTAssertTrue(d.write[0].1.hasPrefix("old\n\n---\n\n**10:30**"))
        let html = "<DL><DT><H3>F</H3><DL><DT><A HREF=\"https://a.org\">A</A></DL></DL>"
        let bm = ioPut(ioRun("import_bookmarks", ioCtx(clip: html), ["folder": "Bookmarks", "mode": "list"]))
        XCTAssertTrue(bm.write[0].1.contains("## F\n\n- [A](https://a.org)"), bm.write[0].1)
        let bn = ioPut(ioRun("import_bookmarks", ioCtx(clip: html), ["folder": "Bm", "mode": "notes"]))
        XCTAssertEqual("Bm/A.md", bn.write[0].0); XCTAssertTrue(bn.write[0].1.contains("url: \"https://a.org\"\ntags: [F]"))
        XCTAssertTrue(ioIsFail(ioRun("import_keep", ioCtx(clip: "not json"), ["folder": "K"])))
        let vc = ioPut(ioRun("import_vcard", ioCtx(clip: "BEGIN:VCARD\nFN:Bo\nEND:VCARD\n"), ["folder": "People"]))
        XCTAssertEqual("People/Bo.md", vc.write[0].0)
        let cs = ioPut(ioRun("import_csv", ioCtx(clip: "t;v\nA;1\n"), ["folder": "Imp", "mode": "notes", "title": "t"]))
        XCTAssertEqual("Imp/A.md", cs.write[0].0); XCTAssertEqual("---\nv: 1\n---\n# A\n", cs.write[0].1)
        let ox = ioPut(ioRun("import_opml", ioCtx(clip: "<opml><body><outline text=\"A\"/></body></opml>"), ["folder": "O", "mode": "list"]))
        XCTAssertEqual("O/Outline.md", ox.write[0].0)
    }
}
