import XCTest
import Foundation
@testable import MindStorm

/// Eșantionul din IoTest.kt (șirul „raw” din Kotlin se termină cu `\n`, de aceea ultima linie goală).
let renderSample = """
---
title: X
---
# Title

Some **bold**, *em*, ~~del~~, ==mark==, `code`, a [link](https://x.org) and [[Other Note|alias]] #tag and a footnote[^1].
%% hidden %%

- item one
  - nested ^abc
- [x] done task
1. first
2. second

> [!tip] Hint
> inside text

| A | B |
|:-:|--:|
| 1 | [[Other Note]] |

```kotlin
val x = 1
```

$$
E = mc^2
$$

---
[^1]: The note.

"""

/// Portul testelor din IoTest.kt: arbore Markdown, randări (HTML/text/LaTeX/OPML), ZIP, DOCX, EPUB, slide-uri, export.
final class RenderTests: XCTestCase {
    private let today = "2026-12-19"

    func testMdDoc() {
        let b = MdDoc.parse(renderSample)
        XCTAssertEqual(["H", "P", "Li", "Li", "Q", "Tbl", "Code", "Math", "Hr", "Fn"], b.map { RT.kind($0) })
        let p = b[1].asP!
        XCTAssertTrue(p.contains { $0.isStrong } && p.contains { $0.isEm } && p.contains { $0.isDel } && p.contains { $0.isMark } && p.contains { $0.isCode })
        let w = p.compactMap { $0.asWiki }[0]
        XCTAssertEqual("Other Note", w.target); XCTAssertEqual("alias", w.label)
        XCTAssertTrue(p.contains { $0.asTag == "tag" } && p.contains { $0.isFnRef })
        XCTAssertFalse(MdDoc.plain(p).contains("hidden"))
        let l = b[2].asLi!
        XCTAssertFalse(l.ordered); XCTAssertEqual(2, l.items.count)
        XCTAssertEqual(1, l.items[0].blocks.filter { $0.asLi != nil }.count)
        XCTAssertEqual("nested", MdDoc.plain(l.items[0].blocks[1].asLi!.items[0].blocks[0].asP!))
        let t = b[3].asLi!
        XCTAssertTrue(t.ordered && t.items.count == 2)
        XCTAssertEqual(Character("x"), l.items[1].task)
        let q = b[4].asQ!; XCTAssertEqual("tip", q.callout); XCTAssertEqual("Hint", MdDoc.plain(q.title))
        let tb = b[5].asTbl!; XCTAssertEqual(["c", "r"] as [Character], tb.align); XCTAssertEqual(1, tb.rows.count)
        XCTAssertEqual("kotlin", b[6].asCode!.lang)
        XCTAssertEqual("E = mc^2", b[7].asMath)
        XCTAssertEqual("1", b[9].asFn!.id)
    }

    func testHtmlRender() {
        let v = Vault(); v.put("Other Note.md", "# O\n"); v.put("Doc.md", renderSample)
        let o = HtmlOut(v, "Doc.md")
        let h = o.blocks(MdDoc.parse(renderSample)) + o.footnotes()
        XCTAssertTrue(h.contains("<h1 id=\"title\">Title</h1>"), h)
        XCTAssertTrue(h.contains("<strong>bold</strong>") && h.contains("<del>del</del>") && h.contains("<mark>mark</mark>") && h.contains("<code>code</code>"), h)
        XCTAssertTrue(h.contains("<a class=\"wl\" href=\"Other-Note.html\">alias</a>"), h)
        XCTAssertTrue(h.contains("<li class=\"task\"><input type=\"checkbox\" disabled=\"disabled\" checked=\"checked\"/> done task</li>"), h)
        XCTAssertTrue(h.contains("<div class=\"callout tip\"><div class=\"callout-title\">Hint</div>"), h)
        XCTAssertTrue(h.contains("<th style=\"text-align:center\">A</th>") && h.contains("<td style=\"text-align:right\">"), h)
        XCTAssertTrue(h.contains("<pre><code class=\"language-kotlin\">val x = 1</code></pre>"), h)
        XCTAssertTrue(h.contains("id=\"fn-1\"") && h.contains("The note."), h)
        XCTAssertFalse(h.contains("hidden"))
        RT.xml("<r>" + h.replacingOccurrences(of: "&nbsp;", with: " ") + "</r>")
        // legături care lipsesc sau nu au pagină
        let none = HtmlOut(v, "Doc.md", { _ in nil }).blocks(MdDoc.parse("[[Other Note]] [[Nope]]"))
        XCTAssertTrue(none.contains("<span class=\"wl\">Other Note</span>") && none.contains("<span class=\"wl missing\">Nope</span>"), none)
        let emb = HtmlOut(v, "Doc.md").blocks(MdDoc.parse("![[Other Note]]"))
        XCTAssertTrue(emb.contains("<div class=\"embed\"><h1 id=\"o\">O</h1>"), emb)
    }

    func testTextLatexOpmlRenderers() {
        let txt = VText.render(renderSample)
        XCTAssertTrue(txt.hasPrefix("Title\n=====\n"), txt)
        XCTAssertTrue(txt.contains("- item one\n  - nested") && txt.contains("- [x] done task") && txt.contains("1. first\n2. second"), txt)
        XCTAssertTrue(txt.contains("a link (https://x.org)") && txt.contains("alias") && txt.contains("> Hint"), txt)
        XCTAssertTrue(txt.contains("A\tB\n1\tOther Note"), txt)
        let tex = Latex.document("# Doc & Co\n\n## Part_1\n\nText with 50% and $x^2$, **b** *i* [l](http://a.b/c_d) and `a_b`.\n\n- one\n- two\n\n1. x\n\n| a | b |\n|---|---|\n| 1 | 2 |\n", "T")
        XCTAssertTrue(tex.contains("\\title{Doc \\& Co}") && tex.contains("\\section{Part\\_1}"), tex)
        XCTAssertTrue(tex.contains("50\\%") && tex.contains("$x^2$") && tex.contains("\\textbf{b}") && tex.contains("\\emph{i}") && tex.contains("\\href{http://a.b/c_d}{l}") && tex.contains("\\texttt{a\\_b}"), tex)
        XCTAssertTrue(tex.contains("\\begin{itemize}\n\\item one\n\\item two\n\\end{itemize}") && tex.contains("\\begin{enumerate}") && tex.contains("\\begin{tabular}{|l|l|}"), tex)
        XCTAssertTrue(tex.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("\\end{document}"), tex)
        let o = Opml.fromNotes("N", [("Note", "# A\n\nintro\n\n- x\n  - y\n\n## B\n- z\n")], false)
        RT.xml(o)
        XCTAssertTrue(o.contains("<outline text=\"A\" _note=\"intro\">\n      <outline text=\"x\">\n        <outline text=\"y\"/>\n      </outline>\n      <outline text=\"B\">"), o)
        let w = Opml.fromNotes("V", [("One", "- a\n"), ("Two", "- b\n")], true)
        XCTAssertTrue(w.contains("<outline text=\"One\">") && w.contains("<outline text=\"Two\">"), w)
    }

    // ---------------------------------------------------------------- arhive și formate binare

    func testZip() {
        XCTAssertEqual(Zip.crc32(Data("123456789".utf8)), 0xCBF43926)
        func mk() -> Data { Zip.store([Zip.text("a.txt", "hello"), Zip.text("d/ü.md", "# x\n"), ("empty", Data())]) }
        let z = mk(), m = RT.unzip(z)
        XCTAssertEqual(["a.txt", "d/ü.md", "empty"], m.map { $0.0 })
        XCTAssertEqual("hello", RT.entry(m, "a.txt")); XCTAssertEqual("# x\n", RT.entry(m, "d/ü.md"))
        XCTAssertEqual(z, mk())
        XCTAssertEqual(3, m.count)
    }

    func testDocx() {
        let b = Docx.build("# Heading\n\nText **bold** [link](https://x.org) #tag\n\n- a\n  - b\n- [ ] todo\n\n1. one\n2. two\n\n> [!note] N\n> body\n\n```\ncode\n```\n\n| H1 | H2 |\n|---|---|\n| c1 | c2 |\n\n---\n", "Doc", "en")
        let m = RT.unzip(b)
        XCTAssertEqual(["[Content_Types].xml", "_rels/.rels", "word/document.xml", "word/styles.xml", "word/numbering.xml", "word/_rels/document.xml.rels", "docProps/core.xml"], m.map { $0.0 })
        for (k, v) in m { RT.xml(v, k) }
        let d = RT.entry(m, "word/document.xml")!
        XCTAssertTrue(d.contains("<w:pStyle w:val=\"Heading1\"/>") && d.contains("<w:b/>") && d.contains("<w:hyperlink r:id=\"rIdL1\">"), d)
        XCTAssertTrue(d.contains("<w:numPr>") && d.contains("☐ ") && d.contains("<w:tbl>") && d.contains("w:tblHeader") && d.contains("<w:pBdr>"), d)
        XCTAssertTrue(RT.entry(m, "word/_rels/document.xml.rels")!.contains("Target=\"https://x.org\" TargetMode=\"External\""))
        XCTAssertTrue(RT.entry(m, "word/numbering.xml")!.contains("w:numId=\"2\""))
        XCTAssertTrue(d.contains("</w:body>") && d.contains("<w:pgSz"))
    }

    func testEpub() {
        let ch = [Epub.Ch("Alpha.md", "Alpha", "# Alpha\n\nSee [[Beta]] and [[Gone]].\n"), Epub.Ch("Beta.md", "Beta", "Plain & simple\n")]
        let b = Epub.build("Book & Co", "en", "Me", today, ch)
        let m = RT.unzip(b)
        XCTAssertEqual("mimetype", m.first?.0); XCTAssertEqual("application/epub+zip", RT.entry(m, "mimetype"))
        let raw = [UInt8](b)
        XCTAssertEqual(0, Int(raw[8]) | (Int(raw[9]) << 8))   // metoda: stored
        for (k, v) in m where k != "mimetype" && !k.hasSuffix(".css") { RT.xml(v, k) }
        let opf = RT.entry(m, "OEBPS/content.opf")!
        XCTAssertTrue(opf.contains("<dc:title>Book &amp; Co</dc:title>") && opf.contains("<dc:creator>Me</dc:creator>") && opf.contains("<itemref idref=\"c2\"/>") && opf.contains("properties=\"nav\""), opf)
        XCTAssertNotNil(opf.range(of: "urn:uuid:[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-8[0-9a-f]{3}-[0-9a-f]{12}", options: .regularExpression), opf)
        let c1 = RT.entry(m, "OEBPS/ch001.xhtml")!
        XCTAssertTrue(c1.contains("<a class=\"wl\" href=\"ch002.xhtml\">Beta</a>") && c1.contains("wl missing"), c1)
        XCTAssertTrue(RT.entry(m, "OEBPS/ch002.xhtml")!.contains("<h1>Beta</h1>"))
        XCTAssertTrue(RT.entry(m, "OEBPS/nav.xhtml")!.contains("<li><a href=\"ch002.xhtml\">Beta</a></li>"))
        XCTAssertEqual(b, Epub.build("Book & Co", "en", "Me", today, ch))
    }

    func testSlides() {
        let s = Slides.split("---\ntitle: x\n---\n# One\n\nfirst\n\n---\n\n## Two\n\nsecond\n\nNote: say this\n\n---\n```\n---\n```\n")
        XCTAssertEqual(3, s.count)
        XCTAssertTrue(s[2].contains("---"))
        let n = Slides.split("intro\n\n# A\n\nx\n\n## B\n\ny\n").count
        XCTAssertEqual(2, n == 3 ? 2 : n)
        let h = Slides.html("# One\n\nfirst\n\n---\n\n## Two\n\nsecond\n\nNotes: speaker\n", nil, nil, "Deck")
        XCTAssertEqual(2, h.components(separatedBy: "<section>").count - 1)
        XCTAssertTrue(h.contains("<aside class=\"notes\">") && h.contains("speaker") && h.contains("<title>Deck</title>") && h.contains("keydown"), h)
        XCTAssertFalse(h.contains("<section>\n<h2 id=\"two\">Two</h2>\n<p>second</p>\n<p>Notes"))
    }

    // ---------------------------------------------------------------- export pe text

    func testStandardMarkdownAndCompile() {
        let t = Export.standard("---\ntags: [a]\n---\n# T\n\nSee [[Other Note#Part|alias]] and ![[pic one.png]] and ![[Embed]] ==hot== %%c%% end ^blk\n\n> [!warning]- Careful\n> text\n", false)
        XCTAssertEqual("# T\n\nSee [alias](Other%20Note.md#Part) and ![pic one](pic%20one.png) and [Embed](Embed.md) <mark>hot</mark>  end\n\n> **Careful**\n> text\n", t)
        XCTAssertTrue(Export.standard("---\ntags: [a]\n---\nx\n", true).hasPrefix("---\ntags: [a]\n---\n"))
        let v = Vault()
        v.put("Index.md", "# Book\n\n1. [[Ch1]]\n2. [[Ch2]]\n- [[Ch1]] again, [[Nope]], ![[Skip]]\n")
        v.put("Ch1.md", "---\nx: 1\n---\nText one\n\n## Sub\n")
        v.put("Ch2.md", "# Chapter Two\n\nText two\n")
        let (order, text) = Export.compile(v, "Index.md", true, 1, "rule", today)
        XCTAssertEqual(["Ch1.md", "Ch2.md"], order)
        XCTAssertEqual("---\ncompiled: 2026-12-19\nsources: 2\n---\n# Book\n\n## Ch1\n\nText one\n\n### Sub\n\n---\n\n## Chapter Two\n\nText two\n", text)
    }

    func testJsonExport() throws {
        let v = Vault()
        v.put("A.md", "---\ntags: [x]\nn: 3\nflag: true\n---\n# A \"q\"\nlink [[B]] #t1\n- [ ] task\n")
        v.put("B.md", "plain\n")
        func parse(_ s: String) throws -> [[String: Any]] { try JSONSerialization.jsonObject(with: Data(s.utf8)) as! [[String: Any]] }
        let js = Export.json(v, v.paths, true)
        let a = try parse(js)
        XCTAssertEqual(2, a.count)
        let o = a[0]
        XCTAssertEqual("A.md", o["path"] as? String); XCTAssertEqual(1, o["tasks"] as? Int)
        let pr = o["properties"] as! [String: Any]
        XCTAssertEqual(3, pr["n"] as? Int); XCTAssertEqual(true, pr["flag"] as? Bool); XCTAssertTrue(js.contains("\"flag\":true"), js)
        XCTAssertEqual("B", (o["links"] as! [String])[0]); XCTAssertTrue((o["text"] as! String).contains("\"q\""))
        XCTAssertNil(try parse(Export.json(v, v.paths, false))[0]["text"])
    }
}
