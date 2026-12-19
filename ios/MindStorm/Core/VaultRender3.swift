import Foundation

// Portul Swift al Render.kt (partea 3): Latex.

enum Latex {
    private static func esc(_ s: String) -> String {
        var b = ""
        for u in s.unicodeScalars {
            switch u {
            case "\\": b += "\\textbackslash{}"
            case "{": b += "\\{"
            case "}": b += "\\}"
            case "$": b += "\\$"
            case "&": b += "\\&"
            case "#": b += "\\#"
            case "^": b += "\\^{}"
            case "_": b += "\\_"
            case "%": b += "\\%"
            case "~": b += "\\~{}"
            case "\u{00A0}": b += "~"
            default: b.unicodeScalars.append(u)
            }
        }
        return b
    }

    private static func label(_ target: String, _ label: String, _ anchor: String) -> String {
        label.isEmpty ? (target.isEmpty ? MDK.trimSet(anchor, "#^", end: false) : target) : label
    }

    /// `open`: notele de subsol aflate în expandare (o notă care se citează pe ea însăși nu mai intră în buclă infinită, cum se întâmpla în Kotlin).
    static func inl(_ k: [MI], _ fns: [String: [MI]] = [:], _ open: Set<String> = []) -> String {
        var b = ""
        for x in k {
            switch x {
            case .t(let s): b += esc(s)
            case .strong(let k): b += "\\textbf{" + inl(k, fns, open) + "}"
            case .em(let k): b += "\\emph{" + inl(k, fns, open) + "}"
            case .del(let k): b += "\\sout{" + inl(k, fns, open) + "}"
            case .mark(let k): b += "\\hl{" + inl(k, fns, open) + "}"
            case .code(let s): b += "\\texttt{" + esc(s) + "}"
            case .link(let k, let url):
                var u = KU.lit(url, "\\", "")
                u = KU.lit(u, "{", "%7B")
                u = KU.lit(u, "}", "%7D")
                u = KU.lit(u, "%", "\\%")
                u = KU.lit(u, "#", "\\#")
                b += "\\href{" + u + "}{" + inl(k, fns, open) + "}"
            case .img(let alt, let url): b += "[" + esc(alt.isEmpty ? url : alt) + "]"
            case .tag(let s): b += "\\#" + esc(s)
            case .math(let tex): b += "$" + tex + "$"
            case .fnRef(let id): if let f = fns[id], !open.contains(id) { b += "\\footnote{" + inl(f, fns, open.union([id])) + "}" }
            case .br: b += "\\\\ "
            case .wiki(let target, let lab, _, let anchor): b += esc(label(target, lab, anchor))
            }
        }
        return b
    }

    private static let heads = ["section", "subsection", "subsubsection", "paragraph", "subparagraph"]

    static func body(_ bs: [MB], _ shift: Int, _ fns: [String: [MI]]) -> String {
        var b = ""
        for x in bs {
            switch x {
            case .h(let level, let ks):
                let lv = level - shift
                let t = inl(ks, fns)
                b += (lv >= 1 && lv <= 5) ? "\\" + heads[lv - 1] + "{" + t + "}\n\n" : "\\textbf{" + t + "}\n\n"
            case .p(let ks): b += inl(ks, fns) + "\n\n"
            case .code(_, let text): b += "\\begin{verbatim}\n" + text + "\n\\end{verbatim}\n\n"
            case .hr: b += "\\medskip\\hrule\\medskip\n\n"
            case .math(let tex): b += "\\[\n" + tex + "\n\\]\n\n"
            case .fn: break
            case .q(let inner, let callout, let title, _):
                b += "\\begin{quote}\n"
                if let co = callout { b += "\\textbf{" + (title.isEmpty ? esc(MDK.capitalized(co)) : inl(title, fns)) + "}\n\n" }
                b += body(inner, shift, fns)
                b += "\\end{quote}\n\n"
            case .li(let items, let ordered, _): b += list(items, ordered, shift, fns) + "\n"
            case .tbl(let head, let rows, let align):
                let w = max(head.count, rows.map { $0.count }.max() ?? 0)
                let spec: [String] = (0..<w).map { i in
                    switch i < align.count ? align[i] : "n" {
                    case "c": return "c"
                    case "r": return "r"
                    default: return "l"
                    }
                }
                b += "\\begin{center}\n\\begin{tabular}{|" + spec.joined(separator: "|") + "|}\n\\hline\n"
                func row(_ r: [[MI]]) -> String {
                    (0..<w).map { i in inl(i < r.count ? r[i] : [], fns) }.joined(separator: " & ") + " \\\\ \\hline\n"
                }
                b += row(head)
                for r in rows { b += row(r) }
                b += "\\end{tabular}\n\\end{center}\n\n"
            }
        }
        return b
    }

    private static func list(_ items: [LItem], _ ordered: Bool, _ shift: Int, _ fns: [String: [MI]]) -> String {
        let env = ordered ? "enumerate" : "itemize"
        var b = "\\begin{" + env + "}\n"
        for it in items {
            b += "\\item "
            if let t = it.task { b += t != " " ? "$\\boxtimes$ " : "$\\square$ " }
            var first = true
            for k in it.blocks {
                if case .p(let ks) = k {
                    if !first { b += "\n\n" }
                    b += inl(ks, fns)
                } else {
                    b += "\n"
                    b += MDK.trimEnd(body([k], shift, fns))
                }
                first = false
            }
            b += "\n"
        }
        return b + "\\end{" + env + "}\n"
    }

    /// Un document complet; titlul e primul H1 (dacă e singurul) și restul titlurilor urcă un nivel.
    static func document(_ note: String, _ title: String, _ lang: String = "en") -> String {
        let bs = MdDoc.parse(note)
        var fns: [String: [MI]] = [:]
        var h1: [Int] = []
        var minLevel: Int? = nil
        for (i, x) in bs.enumerated() {
            switch x {
            case .fn(let id, let ks): fns[id] = ks
            case .h(let level, _):
                if level == 1 { h1.append(i) }
                minLevel = min(minLevel ?? level, level)
            default: break
            }
        }
        let single = h1.count == 1
        var docTitle = title
        var rest = bs
        if single, case .h(_, let ks) = bs[h1[0]] {
            docTitle = MdDoc.plain(ks)
            rest.remove(at: h1[0])
        }
        let shift = single ? 1 : (minLevel ?? 1) - 1
        var head = "\\documentclass[11pt]{article}\n\\usepackage{iftex}\n\\ifPDFTeX\n  \\usepackage[utf8]{inputenc}\n  \\usepackage[T1]{fontenc}\n\\else\n  \\usepackage{fontspec}\n\\fi\n"
        head += "\\usepackage[a4paper,margin=2.5cm]{geometry}\n\\usepackage{amssymb}\n\\usepackage[normalem]{ulem}\n\\usepackage{xcolor}\n\\usepackage{soul}\n\\usepackage[hidelinks]{hyperref}\n\\setlength{\\parindent}{0pt}\n\\setlength{\\parskip}{0.6em}\n"
        return head + "\\title{" + esc(docTitle) + "}\n\\date{}\n\\begin{document}\n\\maketitle\n\n" + MDK.trimEnd(body(rest, shift, fns)) + "\n\n\\end{document}\n"
    }
}
