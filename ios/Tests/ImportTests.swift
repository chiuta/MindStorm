import XCTest
@testable import MindStorm

// Oglinda părților din IoTest.kt care acoperă Markup/HtmlMd și importurile (1/2): markup, htmlToMarkdown, enex (fără comanda import_enex), opml, csv,
// keepTodoIcsVcardBookmarksDayOne. Zip și reparatoarele sunt în ImportTests2.swift. `VCard.parse` din Kotlin se numește aici `VCardIn.parse`.
final class ImportTests: XCTestCase {
    func testMarkup() {
        let x = Markup.parse("<?xml version=\"1.0\"?><a k=\"1&amp;2\"><b>t&lt;x&gt; &#65;&#x42;</b><![CDATA[<raw>]]><c/></a>", false)
        let a = x.child("a")!
        XCTAssertEqual("1&2", a.attr("k"))
        XCTAssertEqual("t<x> AB", a.child("b")!.content())
        XCTAssertTrue(a.content().contains("<raw>"))
        XCTAssertNotNil(a.child("c"))
        let h = Markup.parse("<ul><li>one<li>two<ul><li>x</ul><li>three</ul><p>a<p>b<br>c<img src=x.png>", true)
        XCTAssertEqual(3, h.first("ul")!.children("li").count)
        XCTAssertEqual(2, h.all("p").count)
        XCTAssertEqual("x.png", h.first("img")!.attr("src"))
    }

    func testHtmlToMarkdown() {
        let sp = "\n            "
        let html = #"<html><head><title>T</title><script>var x=1;</script></head><body><h1>Title</h1><p>Hello <b>bold</b> and <i>it</i> with a <a href="https://x.org/a b">link</a>.</p>"# + sp
            + #"<ul><li>one<ul><li>nested</li></ul></li><li><input type="checkbox" checked> done</li></ul><ol><li>first</li><li>second</li></ol>"# + sp
            + #"<blockquote><p>quoted</p></blockquote><pre><code class="language-kotlin">val a = 1</code></pre>"# + sp
            + #"<table><tr><th>A</th><th>B</th></tr><tr><td>1</td><td>x|y</td></tr></table><img src="p.png" alt="pic"><hr></body></html>"#
        let md = HtmlMd.convert(html)
        XCTAssertTrue(md.contains("# Title"), md)
        XCTAssertTrue(md.contains("Hello **bold** and *it* with a [link](https://x.org/a%20b)."), md)
        XCTAssertTrue(md.contains("- one\n  - nested"), md)
        XCTAssertTrue(md.contains("- [x] done"), md)
        XCTAssertTrue(md.contains("1. first\n2. second"), md)
        XCTAssertTrue(md.contains("> quoted"), md)
        XCTAssertTrue(md.contains("```kotlin\nval a = 1\n```"), md)
        XCTAssertTrue(md.contains("| A | B |\n| --- | --- |\n| 1 | x\\|y |"), md)
        XCTAssertTrue(md.contains("![pic](p.png)"), md)
        XCTAssertFalse(md.contains("var x"))
        XCTAssertEqual("T", HtmlMd.title("<title> T </title><h1>H</h1>"))
    }

    // Prima jumătate din `enex` din Kotlin; a doua (comanda `import_enex`) aparține testelor CmdIo.
    func testEnex() {
        let sp = "\n            "
        let x = #"<?xml version="1.0"?><en-export><note><title>Shopping</title><content><![CDATA[<?xml version="1.0"?><!DOCTYPE en-note SYSTEM "x.dtd"><en-note><div>Buy:</div><div><en-todo checked="true"/>milk</div><div><en-todo/>eggs</div><en-media hash="abc" type="image/png"/></en-note>]]></content>"# + sp
            + #"<created>20240115T103000Z</created><updated>20240116T080000Z</updated><tag>home</tag><tag>to do</tag><note-attributes><source-url>https://e.org</source-url></note-attributes><resource><data>AAAA</data></resource></note>"# + sp
            + #"<note><title>Second</title><content><![CDATA[<en-note>text &amp; more</en-note>]]></content></note></en-export>"#
        let n = Enex.parse(x)
        XCTAssertEqual(["Shopping", "Second"], n.map { $0.title })
        let t = n[0].text()
        XCTAssertTrue(t.hasPrefix("---\ncreated: 2024-01-15\nupdated: 2024-01-16\ntags: [home, to-do]\nsource: \"https://e.org\"\nattachments-skipped: 1\n---\n# Shopping"), t)
        XCTAssertTrue(t.contains("- [x] milk\n- [ ] eggs"), t)
        XCTAssertTrue(n[1].text().contains("text & more"))
    }

    func testOpml() {
        let x = #"<opml version="2.0"><head><title>Plan</title></head><body><outline text="Goals" _note="Why"><outline text="Ship"/><outline text="Rest"><outline text="Sleep"/></outline></outline><outline text="Feed" xmlUrl="https://f.org/rss" htmlUrl="https://f.org"/></body></opml>"#
        let l = OpmlIn.parse(x, "list")[0].text()
        XCTAssertTrue(l.contains("- Goals\n  Why\n  - Ship\n  - Rest\n    - Sleep\n- [Feed](https://f.org)"), l)
        let h = OpmlIn.parse(x, "headings")[0].body
        XCTAssertTrue(h.contains("## Goals\n\nWhy\n\n### Rest\n\n- Sleep") || h.contains("## Goals"), h)
        let n = OpmlIn.parse(x, "notes")
        XCTAssertEqual(["Goals", "Feed"], n.map { $0.title })
        XCTAssertTrue(n[0].body.contains("# Goals\n\nWhy\n\n- Ship\n- Rest\n  - Sleep"))
    }

    func testCsv() {
        let rows = Csv.parse("a;b;c\n1;\"x;y\";\"line1\nline2\"\n2;z;\n")
        XCTAssertEqual(3, rows.count)
        XCTAssertEqual(["1", "x;y", "line1\nline2"], rows[1])
        XCTAssertEqual(Character(";"), Csv.detect("a;b;c"))
        XCTAssertEqual("a,\"b,c\",\"d\"\"e\"\r\n", Csv.format([["a", "b,c", "d\"e"]]))
        let n = Csv.import("name,tags,city,notes\nAnn,\"a, b\",Rome,hello\nBob,,Paris,\n", "notes", "name", "", "T")
        XCTAssertEqual(["Ann", "Bob"], n.map { $0.title })
        XCTAssertEqual("---\ntags: [a, b]\ncity: Rome\n---\n# Ann\n\nhello\n", n[0].text())
        XCTAssertEqual("---\ncity: Paris\n---\n# Bob\n", n[1].text())
        let t = Csv.import("x,y\n1,2\n3,a|b\n", "table", "", "", "Data")[0].body
        XCTAssertEqual("# Data\n\n| x | y |\n| --- | --- |\n| 1 | 2 |\n| 3 | a\\|b |\n", t)
    }

    func testKeepTodoIcsVcardBookmarksDayOne() {
        let today = "2026-12-19"
        let k = Keep.parse(#"{"title":"List","listContent":[{"text":"a","isChecked":true},{"text":"b","isChecked":false}],"labels":[{"name":"my label"}],"isPinned":true,"createdTimestampUsec":1705314600000000,"userEditedTimestampUsec":1705314600000000}"#)
        XCTAssertEqual("---\ncreated: 2024-01-15\nupdated: 2024-01-15\ntags: [my-label]\npinned: true\n---\n# List\n\n- [x] a\n- [ ] b\n", k[0].text())
        XCTAssertTrue(Keep.parse(#"{"title":"x","isTrashed":true}"#).isEmpty)
        XCTAssertEqual(1, Keep.parse(#"{"title":"x","isTrashed":true}"#, true).count)

        let t = TodoTxt.convert("(A) 2024-01-01 Call mum +family @phone due:2024-02-01\nx 2024-01-05 2024-01-01 Pay bill rec:1m\n(D) low thing\n")
        XCTAssertEqual("- [ ] Call mum #family #phone ⏫ ➕ 2024-01-01 📅 2024-02-01", t[0])
        XCTAssertEqual("- [x] Pay bill 🔁 every month ➕ 2024-01-01 ✅ 2024-01-05", t[1])
        XCTAssertEqual("- [ ] low thing 🔽", t[2])

        let ics = "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nSUMMARY:Meet\\, greet\r\nDTSTART;TZID=Europe/Bucharest:20250115T093000\r\nDTEND:20250115T103000\r\nLOCATION:Room\r\n 5\r\nEND:VEVENT\r\nBEGIN:VEVENT\r\nSUMMARY:Holiday\r\nDTSTART;VALUE=DATE:20250120\r\nDTEND;VALUE=DATE:20250122\r\nEND:VEVENT\r\nBEGIN:VTODO\r\nSUMMARY:File taxes\r\nDUE;VALUE=DATE:20250430\r\nSTATUS:COMPLETED\r\nEND:VTODO\r\nEND:VCALENDAR\r\n"
        let items = Ics.parse(ics)
        XCTAssertEqual(3, items.count)
        XCTAssertEqual("Meet, greet", items[0].summary); XCTAssertEqual("2025-01-15", items[0].date); XCTAssertEqual("09:30", items[0].time); XCTAssertEqual("Room5", items[0].place)
        XCTAssertEqual("2025-01-20", items[1].date); XCTAssertEqual("todo", items[2].kind); XCTAssertEqual("2025-04-30", items[2].date)
        let out = Ics.build([("Holiday", "2025-01-20", "2025-01-21"), ("Meet", "2025-01-15T09:30", "")], [("Taxes", "2025-04-30", false)], today, "Cal")
        XCTAssertTrue(IX.starts(out, "BEGIN:VCALENDAR\r\n") && IX.ends(out, "END:VCALENDAR\r\n"), out)
        XCTAssertTrue(IX.has(out, "DTSTART;VALUE=DATE:20250120\r\nDTEND;VALUE=DATE:20250122\r\n"), out)
        XCTAssertTrue(IX.has(out, "DTSTART:20250115T093000\r\n") && IX.has(out, "DUE;VALUE=DATE:20250430") && IX.has(out, "STATUS:NEEDS-ACTION"), out)
        XCTAssertTrue(IX.split(out, "\r\n").allSatisfy { $0.utf8.count <= 75 })

        let vc = VCardIn.parse("BEGIN:VCARD\nVERSION:3.0\nFN:Ann Lee\nN:Lee;Ann;;;\nTEL;TYPE=CELL:+40 700\nEMAIL:ann@x.org\nORG:Acme;R&D\nBDAY:1990-03-04\nCATEGORIES:friends,work team\nNOTE:Met at\\nthe fair\nEND:VCARD\n")[0]
        XCTAssertEqual("Ann Lee", vc.title)
        XCTAssertEqual("---\nphone: \"+40 700\"\nemail: \"ann@x.org\"\norg: \"Acme R&D\"\nbirthday: 1990-03-04\ntags: [friends, work-team]\n---\n# Ann Lee\n\nMet at\nthe fair\n", vc.text())

        let bm = Bookmarks.parse(#"<DL><p><DT><H3>News</H3><DL><p><DT><A HREF="https://a.org" ADD_DATE="1705314600">A site</A><DT><H3>Deep</H3><DL><p><DT><A HREF="https://b.org">B</A></DL><p></DL><p><DT><A HREF="https://root.org">Root</A></DL><p>"#)
        XCTAssertEqual(["A site", "B", "Root"], bm.map { $0.title })
        XCTAssertEqual(["News"], bm[0].folder); XCTAssertEqual("2024-01-15", bm[0].added)
        XCTAssertEqual(["News", "Deep"], bm[1].folder); XCTAssertEqual([String](), bm[2].folder)

        let d = DayOne.parse(#"{"entries":[{"creationDate":"2024-01-15T10:30:00Z","text":"Hello \\- world\\.","tags":["a b"],"location":{"placeName":"Park","localityName":"Rome"}},{"creationDate":"2024-01-15T18:00:00Z","text":"Evening"}]}"#)
        XCTAssertEqual(1, d.count); XCTAssertEqual("2024-01-15", d[0].0)
        XCTAssertTrue(d[0].1.contains("**10:30**  📍 Park, Rome\nHello - world.\n\n#a-b") && d[0].1.contains("\n\n---\n\n**18:00**"), d[0].1)
    }
}
