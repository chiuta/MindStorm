import Foundation

// Portul Swift al Render.kt (partea 2): `Text` (în Swift `VText`, ca să nu se ciocnească cu SwiftUI.Text) și Opml.

enum VText {
    static func inl(_ k: [MI]) -> String {
        var b = ""
        for x in k {
            switch x {
            case .link(let k, let url):
                let t = MdDoc.plain(k)
                b += (t.utf16.elementsEqual(url.utf16) || t.isEmpty) ? url : t + " (" + url + ")"
            case .img(let alt, let url): b += alt.isEmpty ? url : alt
            case .fnRef(let id): b += "[" + id + "]"
            case .br: b += "\n"
            case .strong(let k), .em(let k), .del(let k), .mark(let k): b += inl(k)
            default: b += MdDoc.plain([x])
            }
        }
        return b
    }

    static func blocks(_ bs: [MB], _ indent: String = "") -> String {
        var out: [String] = []
        for x in bs {
            switch x {
            case .h(let level, let ks):
                let t = inl(ks)
                let ch = level == 1 ? "=" : (level == 2 ? "-" : "·")
                out.append(t + "\n" + String(repeating: ch, count: max(3, min(t.utf16.count, 60))))
            case .p(let ks): out.append(inl(ks))
            case .code(_, let text): out.append(MDK.split(text).map { "    " + $0 }.joined(separator: "\n"))
            case .hr: out.append("-----")
            case .math(let tex): out.append(tex)
            case .fn(let id, let ks): out.append("[" + id + "] " + inl(ks))
            case .q(let inner, let callout, let title, _):
                var s = ""
                if let co = callout { s = (title.isEmpty ? co.uppercased() : inl(title)) + "\n" }
                s += blocks(inner)
                out.append(MDK.split(s).map { $0.isEmpty ? ">" : "> " + $0 }.joined(separator: "\n"))
            case .li(let items, let ordered, let start): out.append(list(items, ordered, start, 0))
            case .tbl(let head, let rows, _):
                out.append(([head] + rows).map { r in r.map { MDK.split(inl($0)).joined(separator: " ") }.joined(separator: "\t") }.joined(separator: "\n"))
            }
        }
        return MDK.split(out.joined(separator: "\n\n")).map { $0.isEmpty ? $0 : indent + $0 }.joined(separator: "\n")
    }

    private static func list(_ items: [LItem], _ ordered: Bool, _ start: Int, _ level: Int) -> String {
        var b: [String] = []
        var n = start
        for it in items {
            var mark = "- "
            if ordered { mark = "\(n). "; n += 1 }
            if let t = it.task { mark += t != " " ? "[x] " : "[ ] " }
            let pad = String(repeating: "  ", count: level)
            let blank = String(repeating: " ", count: mark.utf16.count)
            var first = true
            for k in it.blocks {
                if case .li(let items2, let o2, let s2) = k { b.append(list(items2, o2, s2, level + 1)); continue }
                let t: String
                if case .p(let ks) = k { t = inl(ks) } else { t = blocks([k]) }
                let ls = MDK.split(t)
                b.append(pad + (first ? mark : blank) + ls[0])
                for r in ls.dropFirst() { b.append(pad + blank + r) }
                first = false
            }
        }
        return b.joined(separator: "\n")
    }

    static func render(_ note: String) -> String { MDK.trim(blocks(MdDoc.parse(note))) + "\n" }
}

enum Opml {
    private final class ON {
        let text: String
        var note: String
        var kids: [ON] = []
        init(_ text: String, _ note: String = "") { self.text = text; self.note = note }
    }

    private static func oneLine(_ s: String) -> String { MDK.split(s).joined(separator: " ") }
    private static func firstLine(_ s: String) -> String { MDK.str(MDK.u(s).prefix(while: { $0 != 10 && $0 != 13 })) }

    private static func fromList(_ items: [LItem]) -> [ON] {
        items.map { it in
            var pre = ""
            if let t = it.task { pre = t != " " ? "[x] " : "[ ] " }
            var tx = ""
            if case .p(let ks)? = it.blocks.first { tx = oneLine(VText.inl(ks)) }
            let n = ON(pre + tx)
            for k in it.blocks.dropFirst() { if case .li(let sub, _, _) = k { n.kids.append(contentsOf: fromList(sub)) } }
            return n
        }
    }

    private static func tree(_ bs: [MB]) -> [ON] {
        var roots: [ON] = []
        var st: [(Int, ON)] = []
        func add(_ n: ON) { if let top = st.last { top.1.kids.append(n) } else { roots.append(n) } }
        for x in bs {
            switch x {
            case .h(let level, let ks):
                let n = ON(oneLine(VText.inl(ks)))
                while let l = st.last, l.0 >= level { st.removeLast() }
                add(n)
                st.append((level, n))
            case .li(let items, _, _): for n in fromList(items) { add(n) }
            case .p(let ks):
                let t = VText.inl(ks)
                if let c = st.last?.1 { c.note = c.note.isEmpty ? t : c.note + "\n" + t } else { add(ON(oneLine(t))) }
            case .code(_, let text):
                let n = ON(firstLine(text))
                n.note = text
                add(n)
            case .q, .tbl, .math:
                let t = VText.blocks([x])
                add(ON(firstLine(t), t))
            default: break
            }
        }
        return roots
    }

    private static func attr(_ s: String) -> String { MDK.split(Markup.escape(s)).joined(separator: "&#10;") }

    private static func emit(_ n: ON, _ b: inout String, _ d: Int) {
        let pad = String(repeating: "  ", count: d)
        b += pad + "<outline text=\"" + attr(n.text) + "\""
        if !n.note.isEmpty { b += " _note=\"" + attr(n.note) + "\"" }
        if n.kids.isEmpty { b += "/>\n" } else {
            b += ">\n"
            for k in n.kids { emit(k, &b, d + 1) }
            b += pad + "</outline>\n"
        }
    }

    /// Una sau mai multe note → OPML; fiecare notă e un nod de sus.
    static func fromNotes(_ title: String, _ notes: [(String, String)], _ wrap: Bool) -> String {
        var b = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<opml version=\"2.0\">\n  <head><title>" + Markup.escape(title) + "</title></head>\n  <body>\n"
        for (name, text) in notes {
            let t = tree(MdDoc.parse(text))
            if wrap {
                let n = ON(name)
                n.kids.append(contentsOf: t)
                emit(n, &b, 2)
            } else { for n in t { emit(n, &b, 2) } }
        }
        return b + "  </body>\n</opml>\n"
    }
}
