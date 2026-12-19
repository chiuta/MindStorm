import Foundation

// Portul Swift al OpsText.kt (2/3): TagOps — operații cu etichete în text: redenumire, ștergere, adăugare, în corp și în proprietățile `tags`.

enum TagOps {
    private static let before = #"(?<![\p{L}\p{N}_/&#\\])#"#
    private static let headRe = RX("^#{1,6}" + KU.WS)

    static func norm(_ t: String) -> String {
        OT.trimC(t.trimmed.removingPrefix("#").trimmed, "/", start: false)
    }

    private static func same(_ tag: String) -> RX {
        RX(before + NSRegularExpression.escapedPattern(for: tag) + #"(?![\p{L}\p{N}_\-])"#, [.caseInsensitive])
    }

    private static func withKids(_ tag: String) -> RX {
        RX(before + NSRegularExpression.escapedPattern(for: tag) + #"(?:/[\p{L}\p{N}_\-/]*)?(?![\p{L}\p{N}_\-])"#, [.caseInsensitive])
    }

    /// Înlocuiește fiecare potrivire din corp (nu din cod, comentarii sau titluri); `f` primește textul potrivit.
    private static func inline(_ text: String, _ r: RX, _ f: (String) -> String) -> String {
        let start = Md.frontmatter(text).1
        let lines = text.lines
        let masked = Md.mask(text).lines
        var out: [String] = []
        out.reserveCapacity(lines.count)
        for (n, line) in lines.enumerated() {
            let m: String = n < masked.count ? masked[n] : line
            if n < start || headRe.test(m) { out.append(line); continue }
            let ms = OT.hits(m.count == line.count ? m : line, r)
            if ms.isEmpty { out.append(line); continue }
            var s = Array(line)
            for h in ms.reversed() {
                let mid = f(KU.sub(s, h.a, h.b))
                s = Array(KU.sub(s, 0, h.a) + mid + KU.sub(s, h.b, s.count))
            }
            out.append(String(s))
        }
        return out.joined(separator: "\n")
    }

    private static func removeInline(_ text: String, _ f: String) -> String {
        let marked = inline(text, withKids(f)) { _ in "\u{0}" }
        if !marked.unicodeScalars.contains("\u{0}") { return text }
        let gap = RX(#"[ \t]*\u0000"#)
        let many = RX(#"[ \t]{2,}"#)
        var out: [String] = []
        for line in marked.lines {
            if !line.unicodeScalars.contains("\u{0}") { out.append(line); continue }
            let lead = String(line.prefix(while: { $0 == " " || $0 == "\t" }))
            let tail = String(line.dropFirst(lead.count))
            let rest = many.replace(gap.replace(tail) { _ in "" }) { _ in " " }.trimmed
            out.append(rest.isEmpty ? "" : lead + rest)
        }
        return out.joined(separator: "\n")
    }

    private static func mapItems(_ items: [String], _ f: String, _ t: String) -> [String] {
        var out: [String] = []
        let fl = KU.lower(f)
        for raw in items {
            let x = norm(raw)
            let low = KU.lower(x)
            let n: String
            if low == fl {
                n = t
            } else if low.hasPrefix(fl + "/") {
                n = t.isEmpty ? "" : t + String(x.dropFirst(f.count))
            } else {
                n = x
            }
            if !n.isEmpty && !out.contains(where: { OT.eqi($0, n) }) { out.append(n) }
        }
        return out
    }

    private static func front(_ text: String, _ f: String, _ t: String) -> String {
        let props = Md.frontmatter(text).0
        var s = text
        for key in ["tags", "tag"] {
            if props[key] == nil { continue }
            let items = Props.items(s, key)
            let mapped = mapItems(items, f, t)
            if mapped == items.map({ norm($0) }) { continue }
            s = mapped.isEmpty ? Props.remove(s, key) : Props.set(s, key, Props.list(mapped))
        }
        return s
    }

    /// Redenumește `from` în `to` (și copiii lui `from/…`); cu `to` gol, șterge eticheta împreună cu copiii.
    static func rename(_ text: String, _ from: String, _ to: String) -> String {
        let f = norm(from)
        let t = norm(to)
        if f.isEmpty { return text }
        let body = t.isEmpty ? removeInline(text, f) : inline(text, same(f)) { _ in "#" + t }
        return front(body, f, t)
    }

    /// Adaugă eticheta în proprietatea `tags`, dacă nota nu o are deja.
    static func add(_ text: String, _ tag: String) -> String {
        let t = norm(tag)
        if t.isEmpty || Md.parse(text).tags.contains(where: { OT.eqi($0, t) }) { return text }
        return Props.addItem(text, "tags", t)
    }

    /// Notele din `paths` al căror text se schimbă, cu textul nou.
    static func renameAll(_ v: Vault, _ paths: [String], _ from: String, _ to: String) -> OMap {
        var out = OMap()
        for p in paths {
            guard let a = v.text(p) else { continue }
            let b = rename(a, from, to)
            if a != b { out[p] = b }
        }
        return out
    }
}
