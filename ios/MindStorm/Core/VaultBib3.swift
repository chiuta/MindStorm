import Foundation

// Portul Swift al Bib.kt (3/3): stiluri de referințe, lista de referințe dintr-o notă, verificări, raportul surselor.

private func jrx(_ p: String) -> TaskKit.Rx { TaskKit.Rx(TaskKit.icu(p)) }

extension Bib {
    /// O intrare de bibliografie, în Markdown (`*…*` = cursiv). `n` = numărul pentru stilul IEEE.
    static func format(_ e: BibEntry, _ style: String, _ n: Int = 0) -> String {
        var ps = names(e)
        if ps.isEmpty { ps = names(e, "editor") }
        let au = authorList(ps, style)
        let title = clean(e.f("title"))
        let y = year(e)
        let container = clean(e.f("journal").isEmpty ? e.f("booktitle") : e.f("journal"))
        let vol = e.f("volume")
        let no = e.f("number")
        let pp = pages(e.f("pages"))
        var pubRaw = e.f("publisher")
        if pubRaw.isEmpty { pubRaw = e.f("school"); if pubRaw.isEmpty { pubRaw = e.f("institution") } }
        let pub = clean(pubRaw)
        let addr = clean(e.f("address"))
        let link = doi(e)
        let ed = e.f("edition")
        let isArticle = e.type == "article"
        let isBook = e.type == "book" || e.type == "booklet" || e.type == "proceedings" || e.type == "manual"
        let isThesis = e.type.hasSuffix("thesis")
        var body = ""
        var head = au.isEmpty ? "" : dot(au) + " "
        var s = ""
        switch style {
        case "apa":
            if isArticle {
                body = dot(title) + " " + ital(container)
                if !vol.isEmpty { body += ", *" + vol + "*" }
                if !no.isEmpty { body += "(" + no + ")" }
                if !pp.isEmpty { body += ", " + pp }
                body += "."
            } else if isBook {
                body = ital(title)
                if !ed.isEmpty { body += " (" + ed + " ed.)" }
                body += ". " + dot(pub)
            } else if isThesis {
                body = ital(title) + " [" + (e.type.hasPrefix("phd") ? "Doctoral dissertation" : "Master's thesis")
                if !pub.isEmpty { body += ", " + pub }
                body += "]."
            } else {
                body = dot(title)
                if !container.isEmpty { body += " In " + ital(container) + (pp.isEmpty ? "" : " (pp. " + pp + ")") + "." }
                if !pub.isEmpty { body += " " + dot(pub) }
            }
            s = head + "(" + y + "). " + body + (link.isEmpty ? "" : " " + link)
        case "mla":
            if isArticle {
                body = "\"" + dot(title) + "\" " + ital(container)
                if !vol.isEmpty { body += ", vol. " + vol }
                if !no.isEmpty { body += ", no. " + no }
                body += ", " + y
                if !pp.isEmpty { body += ", pp. " + pp }
                body += "."
            } else if isBook || isThesis {
                body = ital(title) + ". " + (pub.isEmpty ? "" : pub + ", ") + y + "."
            } else {
                body = "\"" + dot(title) + "\" " + (container.isEmpty ? "" : ital(container) + ", ") + (pub.isEmpty ? "" : pub + ", ") + y
                if !pp.isEmpty { body += ", pp. " + pp }
                body += "."
            }
            s = head + body + (link.isEmpty ? "" : " " + link + ".")
        case "chicago":
            if isArticle {
                body = "\"" + dot(title) + "\" " + ital(container)
                if !vol.isEmpty { body += " " + vol }
                if !no.isEmpty { body += " (" + no + ")" }
                if !pp.isEmpty { body += ": " + pp }
                body += "."
            } else if isBook || isThesis {
                body = ital(title) + ". "
                if !addr.isEmpty && !pub.isEmpty { body += addr + ": " + pub + "." } else if !pub.isEmpty { body += pub + "." }
            } else {
                body = "\"" + dot(title) + "\" "
                if !container.isEmpty { body += "In " + ital(container) + (pp.isEmpty ? "" : ", " + pp) + ". " }
                if !pub.isEmpty { body += pub + "." }
            }
            s = head + y + ". " + body + (link.isEmpty ? "" : " " + link + ".")
        default:
            head = au.isEmpty ? "" : au + ", "
            if isArticle {
                body = "\"" + title + ",\" " + ital(container)
                if !vol.isEmpty { body += ", vol. " + vol }
                if !no.isEmpty { body += ", no. " + no }
                if !pp.isEmpty { body += ", pp. " + pp }
                body += ", " + y + "."
            } else if isBook || isThesis {
                body = ital(title) + ". "
                if !addr.isEmpty && !pub.isEmpty { body += addr + ": " + pub + ", " } else if !pub.isEmpty { body += pub + ", " }
                body += y + "."
            } else {
                body = "\"" + title + ",\" "
                if !container.isEmpty { body += "in " + ital(container) + ", " }
                if !pub.isEmpty { body += pub + ", " }
                body += y
                if !pp.isEmpty { body += ", pp. " + pp }
                body += "."
            }
            var tail = ""
            if !e.f("doi").isEmpty { tail = " doi: " + e.f("doi") + "." } else if !link.isEmpty { tail = " [Online]. Available: " + link }
            s = "[" + String(n) + "] " + head + body + tail
        }
        s = spacesRe.replace(s, with: " ")
        return TaskKit.trim(KU.lit(KU.lit(s, " ,", ","), "..", "."))
    }

    /// Lista de referințe pentru intrările date (în ordinea dată pentru IEEE, alfabetic după autor și an pentru restul).
    static func bibliography(_ entries: [BibEntry], _ style: String) -> [String] {
        if style == "ieee" { return entries.enumerated().map { (p: (offset: Int, element: BibEntry)) -> String in format(p.element, style, p.offset + 1) } }
        func key1(_ e: BibEntry) -> String { names(e).first.map { TaskKit.lower($0.last) } ?? TaskKit.lower(clean(e.f("title"))) }
        let sorted = OT.sorted(entries) { (a: BibEntry, b: BibEntry) -> Bool in
            var c = TaskKit.cmp(key1(a), key1(b))
            if c == 0 { c = TaskKit.cmp(year(a), year(b)) }
            if c == 0 { c = TaskKit.cmp(a.key, b.key) }
            return c < 0
        }
        return sorted.map { format($0, style) }
    }

    private static func hashes(_ l: String) -> Int { l.utf16.prefix(while: { $0 == 35 }).count }

    /// Înlocuiește în `text` secțiunea de referințe (titlul `title`) sau o adaugă la sfârșit. Cu `render`, citările `[@cheie]` devin
    /// citări în text. Întoarce (text nou, chei necunoscute).
    static func apply(_ v: Vault, _ text: String, _ style: String, _ title: String, _ render: Bool) -> (String, [String]) {
        let src = sources(v)
        let keys = cited(text)
        let known: [String] = keys.filter { src.containsKey($0) }
        let missing: [String] = keys.filter { !src.containsKey($0) }
        var t = text
        if render {
            var num: [String: Int] = [:]
            for (i, k) in known.enumerated() { num[k] = i + 1 }
            func numStr(_ k: String) -> String { num[k].map { String($0) } ?? "null" }
            t = groupRe.replace(t) { (m: TaskKit.Hit) -> String in
                var ok: [(String, String)] = []
                for h in keyRe.findAll(m.g[1]) {
                    let k = h.g[1]
                    if let e = src[k]?.1 { ok.append((k, inText(e, style, num[k] ?? 0))) }
                }
                if ok.isEmpty { return m.value }
                if style == "ieee" { return "[" + ok.map { numStr($0.0) }.joined(separator: ", ") + "]" }
                return "(" + ok.map { $0.1.removingPrefix("(").removingSuffix(")") }.joined(separator: "; ") + ")"
            }
            t = keyRe.replace(t) { (m: TaskKit.Hit) -> String in
                let k = m.g[1]
                guard let e = src[k]?.1 else { return m.value }
                let ps: [String] = names(e).map { $0.last }
                var who = ""
                if ps.isEmpty { who = clean(e.f("title")) } else if ps.count == 1 { who = ps[0] }
                else if ps.count == 2 { who = ps[0] + " and " + ps[1] } else { who = ps[0] + " et al." }
                if style == "ieee" { return who + " [" + numStr(k) + "]" }
                return who + " (" + year(e) + ")"
            }
        }
        let list = bibliography(known.compactMap { src[$0]?.1 }, style).joined(separator: "\n\n")
        if list.isEmpty { return (t, missing) }
        let lines: [String] = TaskKit.nl(OT.trimC(t, "\n", start: false))
        let hs = jrx(#"^#+\s+"#)
        var h = -1
        for (i, l) in lines.enumerated() {
            if TaskKit.eqIC(hs.replace(TaskKit.trim(l), with: ""), title) && TaskKit.starts(TaskKit.trimStart(l), "#") { h = i; break }
        }
        var out = ""
        if h >= 0 {
            let lvl = hashes(lines[h])
            var e = h + 1
            while e < lines.count && !(TaskKit.starts(lines[e], "#") && hashes(lines[e]) <= lvl) { e += 1 }
            var parts: [String] = Array(lines[0...h]) + [""] + TaskKit.nl(list)
            if e < lines.count { parts += [""] + Array(lines[e...]) }
            out = parts.joined(separator: "\n")
        } else {
            out = lines.joined(separator: "\n") + "\n\n## " + title + "\n\n" + list
        }
        return (OT.trimC(out, "\n", start: false) + "\n", missing)
    }

    /// Ordinea de parcurgere a unui `HashMap<String, …>` din Java: compartimente după hash, în ordinea inserării.
    private static func javaOrder(_ keys: [String]) -> [String] {
        var cap = 16
        while keys.count * 4 > cap * 3 { cap *= 2 }
        func bucket(_ s: String) -> Int {
            var h: UInt32 = 0
            for u in s.utf16 { h = h &* 31 &+ UInt32(u) }
            return Int((h ^ (h >> 16)) & UInt32(cap - 1))
        }
        let idx: [Int] = Array(keys.indices)
        return idx.sorted { (a: Int, b: Int) -> Bool in
            let x = bucket(keys[a])
            let y = bucket(keys[b])
            return x != y ? x < y : a < b
        }.map { keys[$0] }
    }

    /// Raportul de verificare: citări fără sursă, surse incomplete, chei și DOI repetate.
    static func check(_ v: Vault) -> VReport {
        let src = sources(v)
        var keys: [String: [String]] = [:]
        var keyOrder: [String] = []
        var dois: [String: [String]] = [:]
        var doiOrder: [String] = []
        for p in v.paths {
            guard let pr = v.info(p)?.props else { continue }
            let k = TaskKit.trim(pr["citekey"].map { kStr($0) } ?? "")
            if !k.isEmpty { if keys[k] == nil { keyOrder.append(k) }; keys[k, default: []].append(p) }
            let d = TaskKit.lower(TaskKit.trim(pr["doi"].map { kStr($0) } ?? ""))
            if !d.isEmpty && pr["citekey"] != nil { if dois[d] == nil { doiOrder.append(d) }; dois[d, default: []].append(p) }
        }
        var missing: [RItem] = []
        for p in v.paths {
            if v.info(p)?.props["citekey"] != nil { continue }
            for k in cited(v.text(p) ?? "") where !src.containsKey(k) { missing.append(RItem(text: "@" + k, path: p, sub: Md.baseName(p))) }
        }
        var incomplete: [RItem] = []
        for k in src.keys {
            guard let (path, e) = src[k] else { continue }
            var need: [String] = []
            if e.f("author").isEmpty && e.f("editor").isEmpty { need.append("author") }
            if e.f("title").isEmpty { need.append("title") }
            if e.f("year").isEmpty && e.f("date").isEmpty { need.append("year") }
            if !need.isEmpty { incomplete.append(RItem(text: k, path: path, sub: need.joined(separator: ", "))) }
        }
        func dups(_ m: [String: [String]], _ order: [String]) -> [RItem] {
            var out: [RItem] = []
            for k in javaOrder(order) {
                guard let ps = m[k], ps.count > 1 else { continue }
                out.append(RItem(text: k, path: ps[0], sub: ps.map { Md.baseName($0) }.joined(separator: ", ")))
            }
            return out
        }
        let dupKeys = dups(keys, keyOrder)
        let dupDois = dups(dois, doiOrder)
        var blocks: [RB] = [.h("@t_bib_sources|\(src.count)")]
        blocks.append(.h("@t_bib_missing|\(missing.count)")); if !missing.isEmpty { blocks.append(.l(missing)) }
        blocks.append(.h("@t_bib_incomplete|\(incomplete.count)")); if !incomplete.isEmpty { blocks.append(.l(incomplete)) }
        blocks.append(.h("@t_bib_dup_keys|\(dupKeys.count)")); if !dupKeys.isEmpty { blocks.append(.l(dupKeys)) }
        blocks.append(.h("@t_bib_dup_dois|\(dupDois.count)")); if !dupDois.isEmpty { blocks.append(.l(dupDois)) }
        return VReport(title: "@c_bib_check", blocks: blocks)
    }

    /// Raportul cu toate sursele.
    static func listReport(_ v: Vault) -> VReport {
        let src = sources(v)
        if src.isEmpty { return VReport(title: "@c_bib_list", blocks: [.h("@t_bib_none")]) }
        func key(_ x: (String, BibEntry)) -> String { TaskKit.lower(names(x.1).first?.last ?? "") + year(x.1) }
        let sorted = OT.sortedBy(src.values, key)
        let rows: [[String]] = sorted.map { (x: (String, BibEntry)) -> [String] in
            [x.1.key, names(x.1).map { $0.last }.joined(separator: "; "), year(x.1), clean(x.1.f("title"))]
        }
        let paths: [String?] = sorted.map { $0.0 }
        return VReport(title: "@c_bib_list", blocks: [.t(cols: ["@t_col_key", "@t_col_author", "@t_col_year", "@t_col_title"], rows: rows, paths: paths)])
    }
}
