import Foundation

// Portul Swift al Office.kt, partea Slides: notă → prezentare HTML dintr-un singur fișier (CSS și JS sunt în VaultRenderConst.swift).

enum Slides {
    private static let reRule = RX("^" + KU.WS + #"{0,3}([-*_])(?:"# + KU.WS + #"*\1){2,}"# + KU.WS + "*$")
    private static let reNotes = RX("^" + KU.WS + "*Notes?:" + KU.WS + "*(.*)$")
    private static let reCutHead = RX("^#{1,2}" + KU.WS)

    /// Împarte corpul în diapozitive: după liniile `---`, iar dacă nu există, înaintea fiecărui titlu H1/H2.
    static func split(_ note: String) -> [String] {
        let lines = MdDoc.stripComments(MDK.split(MDK.crlf(MDK.body(note))))
        var slides: [String] = [""]
        var fence = false
        let hasRule = lines.contains { reRule.full($0) != nil && $0.utf16.contains(45) && !MDK.sw($0, "    ") }
        for l in lines {
            let ts = MDK.trimStart(l)
            if MDK.sw(ts, "```") || MDK.sw(ts, "~~~") { fence.toggle() }
            var cut = false
            if !fence {
                if hasRule { cut = reRule.full(l) != nil && MDK.trim(l).utf16.allSatisfy { $0 == 45 || $0 == 32 } } else { cut = reCutHead.test(l) }
            }
            if cut {
                if !MDK.isBlank(slides[slides.count - 1]) { slides.append("") }
                if !hasRule { slides[slides.count - 1] += l + "\n" }
                continue
            }
            slides[slides.count - 1] += l + "\n"
        }
        return slides.map { MDK.trimSet($0, "\n") }.filter { !MDK.isBlank($0) }
    }

    static func html(_ note: String, _ v: Vault?, _ path: String?, _ title: String, _ lang: String = "en") -> String {
        var b = ""
        let slides = split(note)
        for s in slides {
            let lines = MDK.split(s)
            let k = lines.firstIndex(where: { reNotes.full($0) != nil })
            var main = s
            var notes = ""
            if let k = k {
                main = lines[0..<k].joined(separator: "\n")
                notes = ([reNotes.full(lines[k])![1]] + lines[(k + 1)...]).joined(separator: "\n")
            }
            let o = HtmlOut(v, path)
            let body = o.blocks(MdDoc.parse(main))
            b += "<section>\n" + body + o.footnotes()
            if !MDK.isBlank(notes) { b += "<aside class=\"notes\">" + HtmlOut(v, path).blocks(MdDoc.parse(notes)) + "</aside>\n" }
            b += "</section>\n"
        }
        if slides.isEmpty { b += "<section><h1>" + Markup.escape(title) + "</h1></section>\n" }
        var out = "<!doctype html>\n<html lang=\"" + Markup.escape(lang) + "\"><head><meta charset=\"utf-8\">"
        out += "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><title>" + Markup.escape(title) + "</title><style>" + CSS + "</style></head><body>\n"
        out += b + "<div id=\"bar\"></div><div id=\"num\"></div>\n<script>" + JS + "</script></body></html>\n"
        return out
    }
}
