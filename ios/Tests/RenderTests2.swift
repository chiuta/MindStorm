import XCTest
import Foundation
@testable import MindStorm

/// Teste suplimentare ale portului: octeți de referință produși de sursa Kotlin (ZIP, EPUB), `Double.toString` din Java,
/// tratarea CRLF și cazurile în care Kotlin aruncă excepții (note de subsol imbricate / care se citează pe ele însele).
final class RenderTests2: XCTestCase {
    private func hex<S: Sequence>(_ d: S) -> String where S.Element == UInt8 { d.map { String(format: "%02x", $0) }.joined() }

    func testZipReferenceBytes() {
        // valorile vin din rularea sursei Kotlin (Zip.store) pe aceleași intrări
        let z = Zip.store([Zip.text("a.txt", "hello"), Zip.text("d/\u{FC}.md", "# x\n"), ("empty", Data())])
        XCTAssertEqual(293, z.count)
        XCTAssertEqual("c6d18303", String(Zip.crc32(z), radix: 16))
        XCTAssertEqual("504b03041400000000000000210086a61036050000000500000005000000612e74787468656c6c6f", hex(z.prefix(40)))
        XCTAssertEqual("504b050600000000030003009b000000740000000000", hex(z.suffix(22)))
        XCTAssertEqual("504b0506" + String(repeating: "00", count: 18), hex(Zip.store([])))
        let b = [UInt8](z)
        XCTAssertEqual([0, 0], [b[6], b[7]])      // a.txt: nume ASCII, fără indicatorul UTF-8
        XCTAssertEqual([0, 8], [b[46], b[47]])    // d/ü.md: bitul 11 (nume UTF-8)
        XCTAssertEqual(0xCBF43926, Zip.crc32(Data("123456789".utf8)))
        XCTAssertEqual(0, Zip.crc32(Data()))
        XCTAssertEqual(0xE8B7BE43, Zip.crc32(Data("a".utf8)))
    }

    func testEpubReference() {
        let ch = [Epub.Ch("Alpha.md", "Alpha", "# Alpha\n\nSee [[Beta]] and [[Gone]].\n"), Epub.Ch("Beta.md", "Beta", "Plain & simple\n")]
        let b = Epub.build("Book & Co", "en", "Me", "2026-12-19", ch)
        XCTAssertEqual(["mimetype", "META-INF/container.xml", "OEBPS/style.css", "OEBPS/ch001.xhtml", "OEBPS/ch002.xhtml", "OEBPS/nav.xhtml", "OEBPS/toc.ncx", "OEBPS/content.opf"], RT.unzip(b).map { $0.0 })
        XCTAssertEqual(4618, b.count)                                   // octeții produși de Kotlin
        XCTAssertEqual("85528e46", String(Zip.crc32(b), radix: 16))
        let d = Docx.build("# Heading\n\nText **bold** [link](https://x.org) #tag\n\n- a\n  - b\n- [ ] todo\n\n1. one\n2. two\n\n> [!note] N\n> body\n\n```\ncode\n```\n\n| H1 | H2 |\n|---|---|\n| c1 | c2 |\n\n---\n", "Doc", "en")
        XCTAssertEqual(13312, d.count)
        XCTAssertEqual("3515da85", String(Zip.crc32(d), radix: 16))
    }

    func testJavaDoubleToString() {
        let c: [(Double, String)] = [
            (0.5, "0.5"), (1.5, "1.5"), (3.14, "3.14"), (1e-3, "0.001"), (9.99e-4, "9.99E-4"), (1e7, "1.0E7"), (12345678.9, "1.23456789E7"),
            (1e-5, "1.0E-5"), (123456789012.5, "1.234567890125E11"), (1e15, "1.0E15"), (1e21, "1.0E21"), (0.1 + 0.2, "0.30000000000000004"),
            (100.0, "100.0"), (Double(bitPattern: 1), "4.9E-324"), (1.7976931348623157e308, "1.7976931348623157E308"), (0.0001234, "1.234E-4"),
            (1234567.0, "1234567.0"), (9999999.0, "9999999.0"), (12345678.0, "1.2345678E7"), (1.0 / 3.0, "0.3333333333333333"),
            (2.5e-7, "2.5E-7"), (-2.5, "-2.5"), (-0.001, "-0.001"), (-1.0e-4, "-1.0E-4"), (123.456, "123.456"), (0.1, "0.1"),
            (1e-10, "1.0E-10"), (6.02e23, "6.02E23"), (100.5, "100.5"), (9007199254740993.0, "9.007199254740992E15"),
            // subnormale: Java alege zecimalul cu 2 cifre cel mai apropiat când forma cea mai scurtă are o cifră (verificat pe 400k de valori)
            (Double(bitPattern: 2), "9.9E-324"), (Double(bitPattern: 4), "2.0E-323"), (Double(bitPattern: 20), "9.9E-323"), (Double(bitPattern: 5), "2.5E-323"),
        ]
        for (x, s) in c { XCTAssertEqual(s, Export.javaDouble(x), "\(x)") }
        XCTAssertEqual("0.0", Export.javaDouble(0.0)); XCTAssertEqual("-0.0", Export.javaDouble(-0.0))
    }

    func testCrlfBehavesLikeLf() {
        let lf = "---\ntitle: X\n---\n# T\n\nline one\nline two\n\n- a\n- b\n\n> quote\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\n```\ncode\n```\n\nend[^1]\n\n[^1]: note\n"
        let crlf = lf.replacingOccurrences(of: "\n", with: "\r\n")
        XCTAssertEqual(MdDoc.parse(lf).map { RT.kind($0) }, MdDoc.parse(crlf).map { RT.kind($0) })
        func html(_ t: String) -> String { let o = HtmlOut(); return o.blocks(MdDoc.parse(t)) + o.footnotes() }
        XCTAssertEqual(html(lf), html(crlf))
        XCTAssertEqual(VText.render(lf), VText.render(crlf))
        XCTAssertEqual(Latex.document(lf, "T"), Latex.document(crlf, "T"))
        XCTAssertEqual(Opml.fromNotes("N", [("A", lf)], false), Opml.fromNotes("N", [("A", crlf)], false))
        XCTAssertEqual(Slides.split(lf).count, Slides.split(crlf).count)
    }

    func testNestedAndSelfReferencingFootnotes() {
        // În Kotlin: o notă de subsol care trimite la alta dă ConcurrentModificationException în HtmlOut.footnotes(), iar una
        // care se citează pe ea însăși dă StackOverflowError în Latex.inl. Portul Swift le tratează fără excepție/recursie infinită.
        let o = HtmlOut()
        let h = o.blocks(MdDoc.parse("a[^1]\n\n[^1]: one[^2]\n[^2]: two\n")) + o.footnotes()
        XCTAssertTrue(h.contains("id=\"fn-1\"") && h.contains("id=\"fn-2\"") && h.contains("two"), h)
        let loop = "a[^1]\n\n[^1]: loop[^1]\n"
        let tex = Latex.document(loop, "T")
        XCTAssertTrue(tex.contains("\\footnote{loop") && tex.hasSuffix("\\end{document}\n"), tex)
        let o2 = HtmlOut()
        let h2 = o2.blocks(MdDoc.parse(loop)) + o2.footnotes()
        XCTAssertTrue(h2.contains("id=\"fn-1\"") && h2.contains("loop"), h2)
        let e = Epub.build("B", "en", "", "2026-12-19", [Epub.Ch("A.md", "A", loop)])
        RT.xml(RT.entry(RT.unzip(e), "OEBPS/ch001.xhtml") ?? "")
    }

    func testMarkupEscapeAndTitleOf() {
        XCTAssertEqual("a&amp;b &lt;c&gt; &quot;d&quot; 'e'", Markup.escape("a&b <c> \"d\" 'e'"))
        XCTAssertEqual("&amp;lt;", Markup.escape("&lt;"))
        XCTAssertEqual("", Markup.escape(""))
        XCTAssertEqual("Heading", Md.titleOf("Notes/My Note.md", "intro\n# Heading\n"))
        XCTAssertEqual("My Note", Md.titleOf("Notes/My Note.md", "no heading\n## sub\n"))
    }
}
