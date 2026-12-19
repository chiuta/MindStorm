import Foundation

// Portul Swift al Office.kt, partea Docx (1/2): formatări, paragrafe și blocuri. Nota → fișier Word (.docx), din blocurile Markdown.

enum Docx {
    static let W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
    static let R = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"

    struct Fm {
        var b = false
        var i = false
        var s = false
        var code = false
        var mark = false
        var link = false
        var sup = false
        var color = ""

        func with(_ edit: (inout Fm) -> Void) -> Fm {
            var g = self
            edit(&g)
            return g
        }

        func xml() -> String {
            var x = ""
            if code { x += #"<w:rFonts w:ascii="Consolas" w:hAnsi="Consolas" w:cs="Consolas"/>"# }
            if b { x += "<w:b/>" }
            if i { x += "<w:i/>" }
            if s { x += "<w:strike/>" }
            let col = link ? "0563C1" : color
            if !col.isEmpty { x += #"<w:color w:val=""# + col + #""/>"# }
            if code { x += #"<w:sz w:val="20"/>"# }
            if mark { x += #"<w:highlight w:val="yellow"/>"# }
            if link { x += #"<w:u w:val="single"/>"# }
            if sup { x += #"<w:vertAlign w:val="superscript"/>"# }
            return x.isEmpty ? "" : "<w:rPr>" + x + "</w:rPr>"
        }
    }

    final class St {
        var rels: [String] = []
        var nums: [Int] = []
    }

    static func esc(_ s: String) -> String { Markup.escape(s) }

    static func run(_ t: String, _ f: Fm) -> String {
        t.isEmpty ? "" : "<w:r>" + f.xml() + #"<w:t xml:space="preserve">"# + esc(t) + "</w:t></w:r>"
    }

    static func runs(_ k: [MI], _ f: Fm, _ st: St) -> String {
        var b = ""
        for x in k {
            switch x {
            case .t(let s): b += run(s, f)
            case .strong(let k): b += runs(k, f.with { $0.b = true }, st)
            case .em(let k): b += runs(k, f.with { $0.i = true }, st)
            case .del(let k): b += runs(k, f.with { $0.s = true }, st)
            case .mark(let k): b += runs(k, f.with { $0.mark = true }, st)
            case .code(let s): b += run(s, f.with { $0.code = true })
            case .link(let k, let url):
                st.rels.append(url)
                let id = "rIdL" + String(st.rels.count)
                let inner = runs(k, f.with { $0.link = true }, st)
                b += #"<w:hyperlink r:id=""# + id + #"">"# + inner + "</w:hyperlink>"
            case .wiki(let target, let label, let embed, let anchor):
                let lab = label.isEmpty ? (target.isEmpty ? MDK.trimSet(anchor, "#^", end: false) : target) : label
                b += run((embed ? "[" : "") + lab + (embed ? "]" : ""), f)
            case .img(let alt, let url): b += run("[" + (alt.isEmpty ? url : alt) + "]", f)
            case .tag(let s): b += run("#" + s, f.with { $0.color = "00796B" })
            case .math(let tex): b += run(tex, f.with { $0.i = true })
            case .fnRef(let id): b += run("[" + id + "]", f.with { $0.sup = true })
            case .br: b += "<w:r><w:br/></w:r>"
            }
        }
        return b
    }

    static func para(_ style: String, _ body: String, _ extra: String = "", num: String = "", ind: Int = 0, after: Int = -1) -> String {
        var b = ""
        if !style.isEmpty { b += #"<w:pStyle w:val=""# + style + #""/>"# }
        b += num + extra
        if after >= 0 { b += #"<w:spacing w:after=""# + String(after) + #""/>"# }
        if ind > 0 { b += #"<w:ind w:left=""# + String(ind) + #""/>"# }
        return "<w:p>" + (b.isEmpty ? "" : "<w:pPr>" + b + "</w:pPr>") + body + "</w:p>"
    }

    static let quoteBorder = #"<w:pBdr><w:left w:val="single" w:sz="18" w:space="8" w:color="7E57C2"/></w:pBdr>"#
    static let shdLight = #"<w:shd w:val="clear" w:color="auto" w:fill="F4F1FA"/>"#

    static func blocks(_ bs: [MB], _ st: St, _ ind: Int, _ extra: String) -> String {
        var b = ""
        for x in bs {
            switch x {
            case .h(let level, let ks): b += para("Heading" + String(level), runs(ks, Fm(), st), extra, ind: ind)
            case .p(let ks): b += para("", runs(ks, Fm(), st), extra, ind: ind)
            case .code(_, let text):
                for l in MDK.split(text) { b += para("Code", run(l, Fm(code: true)), shdLight, ind: ind, after: 0) }
            case .hr:
                b += para("", "", #"<w:pBdr><w:bottom w:val="single" w:sz="6" w:space="1" w:color="999999"/></w:pBdr>"#, ind: ind)
            case .math(let tex): b += para("", run(tex, Fm(i: true)), #"<w:jc w:val="center"/>"#)
            case .fn(let id, let ks):
                let head = run("[" + id + "] ", Fm(sup: true))
                b += para("", head + runs(ks, Fm(), st), extra, ind: ind)
            case .q(let inner, let callout, let title, _):
                let e = quoteBorder + (callout != nil ? shdLight : "")
                if let co = callout {
                    let t = title.isEmpty ? run(MDK.capitalized(co), Fm(b: true)) : runs(title, Fm(b: true), st)
                    b += para("", t, e, ind: ind + 240, after: 0)
                }
                b += blocks(inner, st, ind + 240, e)
            case .li(let items, let ordered, let start): b += list(items, ordered, start, st, 0, ind)
            case .tbl(let head, let rows, let align): b += table(head, rows, align, st)
            }
        }
        return b
    }

    static func list(_ items: [LItem], _ ordered: Bool, _ start: Int, _ st: St, _ level: Int, _ ind: Int) -> String {
        var b = ""
        let numId: Int
        if ordered { st.nums.append(start); numId = 1 + st.nums.count } else { numId = 1 }
        for it in items {
            var first = true
            for k in it.blocks {
                switch k {
                case .li(let i2, let o2, let s2): b += list(i2, o2, s2, st, level + 1, ind)
                case .p(let ks) where first:
                    var box = ""
                    if let t = it.task { box = run(t != " " ? "☒ " : "☐ ", Fm()) }
                    let num = #"<w:numPr><w:ilvl w:val=""# + String(min(level, 8)) + #""/><w:numId w:val=""# + String(numId) + #""/></w:numPr>"#
                    b += para("ListParagraph", box + runs(ks, Fm(), st), num: num, ind: 0, after: 60)
                default: b += blocks([k], st, ind + 720 * (level + 1), "")
                }
                first = false
            }
        }
        return b
    }
}
