import XCTest
import Foundation
@testable import MindStorm

/// Compară ieșirile Swift cu amprentele (crc32:octeți) ale ieșirilor sursei Kotlin portate, calculate o singură dată
/// pe aceleași intrări (tabelul `RG`, generat). Verifică, fără JVM, că arborele, HTML-ul, textul, LaTeX-ul, OPML-ul,
/// arhivele DOCX/EPUB, slide-urile, Markdown-ul standard și JSON-ul sunt identice octet cu octet cu cele din Kotlin.
final class RenderGoldenTests: XCTestCase {
    private func fp(_ s: String) -> String { let d = Data(s.utf8); return String(Zip.crc32(d), radix: 16) + ":" + String(d.count) }
    private func fpz(_ z: Data) -> String { String(Zip.crc32(z), radix: 16) + ":" + String(z.count) }

    private static func dumpI(_ k: [MI]) -> String {
        var b = ""
        for x in k {
            switch x {
            case .t(let s): b += "T[" + s + "]"
            case .strong(let k): b += "S{" + dumpI(k) + "}"
            case .em(let k): b += "E{" + dumpI(k) + "}"
            case .del(let k): b += "D{" + dumpI(k) + "}"
            case .mark(let k): b += "M{" + dumpI(k) + "}"
            case .code(let s): b += "C[" + s + "]"
            case .link(let k, let url): b += "L{" + dumpI(k) + "|" + url + "}"
            case .wiki(let t, let l, let e, let a): b += "W[" + t + "|" + l + "|" + (e ? "true" : "false") + "|" + a + "]"
            case .img(let alt, let url): b += "I[" + alt + "|" + url + "]"
            case .tag(let s): b += "G[" + s + "]"
            case .math(let t): b += "X[" + t + "]"
            case .fnRef(let id): b += "F[" + id + "]"
            case .br: b += "<br>"
            }
        }
        return b
    }

    private static func dumpB(_ bs: [MB], _ ind: String = "") -> String {
        var b = ""
        for x in bs {
            switch x {
            case .h(let l, let k): b += ind + "H" + String(l) + " " + dumpI(k) + "\n"
            case .p(let k): b += ind + "P " + dumpI(k) + "\n"
            case .li(let items, let o, let s):
                b += ind + "LI " + (o ? "true" : "false") + " " + String(s) + "\n"
                for it in items {
                    let t = it.task.map { "[" + String(String($0).utf16.first!) + "]" } ?? ""
                    b += ind + " - " + t + "\n" + dumpB(it.blocks, ind + "    ")
                }
            case .q(let bl, let c, let t, let f): b += ind + "Q " + (c ?? "null") + "|" + dumpI(t) + "|" + f + "\n" + dumpB(bl, ind + "    ")
            case .code(let l, let t): b += ind + "CODE " + l + "|" + t + "\n"
            case .tbl(let h, let rows, let al):
                b += ind + "TBL " + String(al) + "\n" + ind + " H " + h.map { dumpI($0) }.joined(separator: " ¦ ") + "\n"
                for r in rows { b += ind + " R " + r.map { dumpI($0) }.joined(separator: " ¦ ") + "\n" }
            case .math(let t): b += ind + "MATH " + t + "\n"
            case .fn(let id, let k): b += ind + "FN " + id + " " + dumpI(k) + "\n"
            case .hr: b += ind + "HR\n"
            }
        }
        return b
    }

    /// Toate ieșirile pe un text (aceleași apeluri ca în harness-ul Kotlin care a produs tabelul).
    private func outputs(_ t: String) -> [String: String] {
        var r: [String: String] = [:]
        r["parse"] = fp(Self.dumpB(MdDoc.parse(t)))
        let o0 = HtmlOut()
        r["html0"] = fp(o0.blocks(MdDoc.parse(t)) + o0.footnotes())
        let v = Vault()
        v.put("Other Note.md", "# O\n\nBody\n\n## Part\npart text\n\n## Other\nother\n")
        v.put("Sub/Deep.md", "# Deep\n")
        v.put("Doc.md", t)
        let ov = HtmlOut(v, "Doc.md")
        r["htmlv"] = fp(ov.blocks(MdDoc.parse(t)) + ov.footnotes())
        r["text"] = fp(VText.render(t))
        r["latex"] = fp(Latex.document(t, "Title", "en"))
        r["opml1"] = fp(Opml.fromNotes("T", [("N", t)], false))
        r["opml2"] = fp(Opml.fromNotes("T", [("N", t), ("M", "- a\n")], true))
        let z = Docx.build(t, "Doc", "en")
        r["docx"] = fpz(z)
        r["docxdoc"] = fp(RT.entry(RT.unzip(z), "word/document.xml") ?? "")
        let ep = Epub.build("Book", "en", "Me", "2026-12-19", [Epub.Ch("A.md", "A", t), Epub.Ch("B.md", "B", "[[A]] see [[A#Head]] ![[A]]\n")])
        r["epub"] = fpz(ep)
        r["epubch"] = fp(RT.entry(RT.unzip(ep), "OEBPS/ch001.xhtml") ?? "")
        r["slsplit"] = fp(Slides.split(t).joined(separator: "\u{01}"))
        r["slhtml"] = fp(Slides.html(t, nil, nil, "Deck", "en"))
        r["std1"] = fp(Export.standard(t, false))
        r["std2"] = fp(Export.standard(t, true))
        // JSON: doar fără CR (analiza proprietăților/legăturilor din baza Swift, VaultMd.swift, nu tratează CRLF ca Kotlin)
        if !t.unicodeScalars.contains("\r") { let jv = Vault(); jv.put("N.md", t); r["json"] = fp(Export.json(jv, ["N.md"], true)) }
        r["plain"] = fp(MdDoc.plain(MdDoc.inline(t)) + "\u{01}" + Self.dumpI(MdDoc.inline(t)))
        return r
    }

    func testKotlinGoldenFingerprints() {
        XCTAssertEqual(21, RG.cases.count)
        var compared = 0
        for (n, c) in RG.cases.enumerated() {
            let got = outputs(c.text)
            for (k, want) in c.fp.sorted(by: { $0.key < $1.key }) {
                guard let g = got[k] else { continue }
                compared += 1
                XCTAssertEqual(g, want, "caz \(n) \(k): \(String(c.text.debugDescription.prefix(60)))")
            }
        }
        XCTAssertGreaterThan(compared, 300)
    }

    func testKotlinGoldenCompile() {
        let cv = Vault()
        cv.put("Index.md", "# Book\n\n1. [[Ch1]]\n2. [[Ch2]]\n- [[Ch1]] again, [[Nope]], ![[Skip]]\n")
        cv.put("Ch1.md", "---\nx: 1\n---\nText one\n\n## Sub\n\n```\n# not head\n```\n")
        cv.put("Ch2.md", "# Chapter Two\n\nText two\n\n### Deep\n")
        for (k, p) in [(true, 1, "rule"), (false, 0, "pagebreak"), (true, -1, "x"), (false, 5, "rule")].enumerated() {
            let (o, tx) = Export.compile(cv, "Index.md", p.0, p.1, p.2, "2026-12-19")
            XCTAssertEqual(RG.compile[k], fp(o.joined(separator: ",") + "\u{01}" + tx), "varianta \(k)")
        }
    }
}
