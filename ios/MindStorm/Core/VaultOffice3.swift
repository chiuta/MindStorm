import Foundation

// Portul Swift al Office.kt, partea Epub: una sau mai multe note → carte EPUB 3 (un capitol pe notă).

enum Epub {
    struct Ch {
        let path: String
        let title: String
        let text: String
        init(_ path: String, _ title: String, _ text: String) { self.path = path; self.title = title; self.text = text }
    }

    private static func esc(_ s: String) -> String { Markup.escape(s) }

    private static func pad(_ s: String, _ n: Int) -> String { String(repeating: "0", count: max(0, n - s.count)) + s }

    /// Identificator de tip UUID, determinist (FNV pe unități UTF-16), la fel ca în Kotlin.
    private static func uid(_ s: String) -> String {
        var h: UInt64 = 0xcbf29ce484222325
        for c in s.utf16 { h ^= UInt64(c); h = h &* 0x100000001b3 }
        let g: UInt64 = 0x84222325 ^ (h >> 17)
        let hex = Array((pad(String(h, radix: 16), 16) + pad(String(g &* 31 &+ h, radix: 16), 16)).suffix(32))
        func sub(_ a: Int, _ b: Int) -> String { String(hex[a..<b]) }
        return sub(0, 8) + "-" + sub(8, 12) + "-4" + sub(13, 16) + "-8" + sub(17, 20) + "-" + sub(20, 32)
    }

    private static func page(_ title: String, _ lang: String, _ body: String) -> String {
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE html>\n<html xmlns=\"http://www.w3.org/1999/xhtml\" xmlns:epub=\"http://www.idpf.org/2007/ops\" xml:lang=\"\(lang)\" lang=\"\(lang)\">"
            + "<head><meta charset=\"utf-8\"/><title>\(esc(title))</title><link rel=\"stylesheet\" type=\"text/css\" href=\"style.css\"/></head><body>\n\(body)</body></html>\n"
    }

    static func build(_ title: String, _ lang: String, _ author: String, _ date: String, _ chapters: [Ch]) -> Data {
        let included = Vault()
        for c in chapters { included.put(c.path, c.text) }
        func file(_ p: String) -> String {
            let n = (chapters.firstIndex(where: { $0.path == p }) ?? -1) + 1
            return "ch" + pad(String(n), 3) + ".xhtml"
        }
        let id = "urn:uuid:" + uid(title + "|" + chapters.map { $0.path }.joined(separator: "|"))
        var ents: [(String, Data)] = []
        ents.append(Zip.text("mimetype", "application/epub+zip"))
        ents.append(Zip.text("META-INF/container.xml", "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<container version=\"1.0\" xmlns=\"urn:oasis:names:tc:opendocument:xmlns:container\"><rootfiles><rootfile full-path=\"OEBPS/content.opf\" media-type=\"application/oebps-package+xml\"/></rootfiles></container>\n"))
        ents.append(Zip.text("OEBPS/style.css", KU.lit(Css.PAGE, "max-width:44rem;margin:2rem auto;padding:0 1rem;", "margin:1em;") + ".wl.missing{color:inherit}\n"))
        var manifest = "", spine = "", navLis = "", ncx = ""
        for (i, c) in chapters.enumerated() {
            let out = HtmlOut(included, c.path, { file($0) })
            let blocks = MdDoc.parse(c.text)
            let body = out.blocks(blocks) + out.footnotes()
            var hasH1 = false
            for x in blocks { if case .h(let level, _) = x, level == 1 { hasH1 = true; break } }
            ents.append(Zip.text("OEBPS/" + file(c.path), page(c.title, lang, (hasH1 ? "" : "<h1>" + esc(c.title) + "</h1>\n") + body)))
            manifest += "<item id=\"c\(i + 1)\" href=\"\(file(c.path))\" media-type=\"application/xhtml+xml\"/>\n"
            spine += "<itemref idref=\"c\(i + 1)\"/>\n"
            navLis += "<li><a href=\"\(file(c.path))\">\(esc(c.title))</a></li>\n"
            ncx += "<navPoint id=\"n\(i + 1)\" playOrder=\"\(i + 1)\"><navLabel><text>\(esc(c.title))</text></navLabel><content src=\"\(file(c.path))\"/></navPoint>\n"
        }
        ents.append(Zip.text("OEBPS/nav.xhtml", page(title, lang, "<nav epub:type=\"toc\" id=\"toc\"><h1>\(esc(title))</h1>\n<ol>\n\(navLis)</ol></nav>\n")))
        ents.append(Zip.text("OEBPS/toc.ncx", "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<ncx xmlns=\"http://www.daisy.org/z3986/2005/ncx/\" version=\"2005-1\"><head><meta name=\"dtb:uid\" content=\"\(id)\"/></head><docTitle><text>\(esc(title))</text></docTitle><navMap>\n\(ncx)</navMap></ncx>\n"))
        var opf = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<package xmlns=\"http://www.idpf.org/2007/opf\" version=\"3.0\" unique-identifier=\"bookid\" xml:lang=\"\(lang)\">"
        opf += "<metadata xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><dc:identifier id=\"bookid\">\(id)</dc:identifier><dc:title>\(esc(title))</dc:title><dc:language>\(lang)</dc:language>"
        opf += MDK.isBlank(author) ? "" : "<dc:creator>\(esc(author))</dc:creator>"
        opf += "<meta property=\"dcterms:modified\">\(date)T00:00:00Z</meta></metadata>\n<manifest>\n<item id=\"nav\" href=\"nav.xhtml\" media-type=\"application/xhtml+xml\" properties=\"nav\"/>\n"
        opf += "<item id=\"ncx\" href=\"toc.ncx\" media-type=\"application/x-dtbncx+xml\"/>\n<item id=\"css\" href=\"style.css\" media-type=\"text/css\"/>\n\(manifest)</manifest>\n<spine toc=\"ncx\">\n\(spine)</spine></package>\n"
        ents.append(Zip.text("OEBPS/content.opf", opf))
        return Zip.store(ents)
    }
}
