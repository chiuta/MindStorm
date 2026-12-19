import Foundation

// Portul Swift al Bib.kt (2/3): note-sursă, export .bib, citări în text, nume de autori.

private func jrx(_ p: String) -> TaskKit.Rx { TaskKit.Rx(TaskKit.icu(p)) }

extension Bib {
    // ---- note-sursă ----

    private static let skipProps: Set<String> = ["citekey", "entrytype", "tags", "aliases", "cssclasses", "created", "modified"]
    private static let wikiRe = jrx(#"\[\[([^\[\]|#^\n]+)(?:#[^\[\]|\n]*)?(?:\|[^\[\]\n]*)?\]\]"#)
    private static let itemA = RX(#"^\s+-\s+(.*)$"#)
    private static let itemB = RX(#"^-\s+(.*)$"#)

    /// `[[Notă|alias]]` ca „alias”, `[[Notă]]` ca „Notă” (ca Fields.unwiki din Kotlin).
    private static func unwiki(_ s: String) -> String {
        if !s.contains("[[") { return s }
        return wikiRe.replace(s) { (h: TaskKit.Hit) -> String in
            let alias = h.g[0].after("|", "").removingSuffix("]]")
            return alias.isEmpty ? TaskKit.trim(h.g[1]) : alias
        }
    }

    /// Fields.num: număr întreg fără „.0”, altfel rotunjit la 6 zecimale.
    private static func num(_ d: Double) -> String {
        if d == d.rounded(.down) && !d.isInfinite && abs(d) < 1e15 { return String(OT.toLong(d)) }
        let r = (d * 1e6 + 0.5).rounded(.down) / 1e6
        if r == r.rounded(.down) { return String(OT.toLong(r)) }
        return "\(r)"
    }

    /// Fields.show: textul unei valori de proprietate pentru celule.
    private static func show(_ x: PV) -> String {
        switch x {
        case .n(let d): return num(d)
        case .b(let b): return b ? "true" : "false"
        case .l(let a): return a.map { show($0) }.joined(separator: ", ")
        case .s(let s): return unwiki(s)
        }
    }

    /// `toString()` din Kotlin pentru o valoare de proprietate (numerele sunt Double: „2020.0”).
    static func kStr(_ x: PV) -> String {
        switch x {
        case .s(let s): return s
        case .b(let b): return b ? "true" : "false"
        case .n(let d): return (d == d.rounded(.down) && abs(d) < 1e7) ? String(OT.toLong(d)) + ".0" : "\(d)"
        case .l(let a): return "[" + a.map { kStr($0) }.joined(separator: ", ") + "]"
        }
    }

    /// Cheile din front matter în ordinea din text (un `Dictionary` nu o păstrează; în Kotlin e un LinkedHashMap).
    private static func propOrder(_ text: String) -> [String] {
        let st = Md.frontmatter(text).1
        if st < 2 { return [] }
        let lines = text.lines
        var keys: [String] = []
        var key: String? = nil
        for raw in lines[1..<(st - 1)] {
            if raw.trimmed.isEmpty || raw.trimmingCharacters(in: .whitespaces).hasPrefix("#") { continue }
            if (itemA.full(raw) ?? itemB.full(raw)) != nil && key != nil { continue }
            guard let i = raw.firstIndex(of: ":"), i != raw.startIndex else { continue }
            let k = String(raw[..<i]).trimmed
            key = k
            if !keys.contains(k) { keys.append(k) }
        }
        return keys
    }

    /// Sursele din vault: notele cu proprietatea `citekey`. cheie → (cale, intrare).
    static func sources(_ v: Vault) -> BibSources {
        var m = BibSources()
        for p in v.paths {
            guard let pr = v.info(p)?.props else { continue }
            let key = TaskKit.trim(pr["citekey"].map { kStr($0) } ?? "")
            if key.isEmpty || m.containsKey(key) { continue }
            var order = propOrder(v.text(p) ?? "")
            for k in pr.keys.sorted() where !order.contains(k) { order.append(k) }
            var fs: [(String, String)] = []
            for k in order {
                guard let x = pr[k], !skipProps.contains(k) else { continue }
                var val = ""
                if case .l(let a) = x {
                    val = a.map { show($0) }.joined(separator: (k == "author" || k == "editor") ? " and " : ", ")
                } else {
                    val = show(x)
                }
                fs.append((TaskKit.lower(k), val))
            }
            let et: String = pr["entrytype"].map { TaskKit.lower(kStr($0)) } ?? "misc"
            m.add(key, p, BibEntry(type: et, key: key, fields: fs))
        }
        return m
    }

    private static let noteOrder: [String] = ["author", "editor", "year", "date", "title", "journal", "booktitle", "publisher", "address", "school",
        "institution", "edition", "volume", "number", "pages", "doi", "isbn", "url", "note"]

    /// Textul notei-sursă pentru o intrare BibTeX.
    static func note(_ e: BibEntry) -> String {
        var sb = "---\n"
        sb += "citekey: " + Props.scalar(e.key) + "\nentrytype: " + e.type + "\n"
        var used = Set<String>()
        for k in noteOrder + e.fieldKeys {
            if !e.fieldKeys.contains(k) { continue }
            let v = e.f(k)
            if !used.insert(k).inserted || TaskKit.isBlank(v) { continue }
            sb += k + ": " + Props.scalar(clean(v)) + "\n"
        }
        let title = clean(e.f("title"))
        sb += "tags: " + Props.list(["source"]) + "\n---\n\n# " + (title.isEmpty ? e.key : title) + "\n"
        return sb
    }

    private static func esc(_ s: String) -> String {
        KU.lit(KU.lit(KU.lit(KU.lit(KU.lit(s, "&", "\\&"), "%", "\\%"), "#", "\\#"), "$", "\\$"), "_", "\\_")
    }

    /// Fișier `.bib` din intrările date.
    static func toBib(_ es: [BibEntry]) -> String {
        es.map { (e: BibEntry) -> String in
            var s = "@" + e.type + "{" + e.key + ",\n"
            for (k, v) in e.fields where !TaskKit.isBlank(v) { s += "  " + k + " = {" + esc(v) + "},\n" }
            return s + "}\n"
        }.joined(separator: "\n")
    }

    // ---- citări în text ----

    static let keyRe = jrx(#"(?<![\p{L}\p{N}_])@([A-Za-z0-9_](?:[A-Za-z0-9_:\-+./]*[A-Za-z0-9_])?)"#)
    static let groupRe = jrx(#"\[([^\[\]\n]*@[^\[\]\n]*)\]"#)

    /// Cheile citate în text, în ordinea primei apariții.
    static func cited(_ text: String) -> [String] {
        var out: [String] = []
        var seen = Set<String>()
        for h in keyRe.findAll(Md.mask(text)) where seen.insert(h.g[1]).inserted { out.append(h.g[1]) }
        return out
    }

    static func year(_ e: BibEntry) -> String {
        let y = e.f("year")
        if !y.isEmpty { return y }
        let d = TaskKit.take(e.f("date"), 4)
        return d.isEmpty ? "n.d." : d
    }

    /// Citarea în text pentru o intrare: (Autor, an) / (Autor an) / [n].
    static func inText(_ e: BibEntry, _ style: String, _ n: Int = 0) -> String {
        var ps = names(e)
        if ps.isEmpty { ps = names(e, "editor") }
        let last: [String] = ps.map { $0.last }
        var who = ""
        if last.isEmpty { who = clean(e.f("title")) }
        else if last.count == 1 { who = last[0] }
        else if last.count == 2 { who = last[0] + (style == "apa" ? " & " : " and ") + last[1] }
        else if style != "apa" && style != "mla" && last.count == 3 { who = last[0] + ", " + last[1] + ", and " + last[2] }
        else { who = last[0] + " et al." }
        switch style {
        case "apa": return "(" + who + ", " + year(e) + ")"
        case "mla": return "(" + who + ")"
        case "ieee": return "[" + String(n) + "]"
        default: return "(" + who + " " + year(e) + ")"
        }
    }

    private static let dashRe = jrx(#"\s*[-–—]+\s*"#)

    static func pages(_ s: String) -> String { dashRe.replace(clean(s), with: "–") }

    static func doi(_ e: BibEntry) -> String {
        let d = e.f("doi")
        if d.isEmpty { return e.f("url") }
        return TaskKit.starts(d, "http") ? d : "https://doi.org/" + d
    }

    static func dot(_ s: String) -> String {
        guard let l = s.utf16.last else { return s }
        return (l == 46 || l == 63 || l == 33) ? s : s + "."
    }

    static func ital(_ s: String) -> String { s.isEmpty ? "" : "*" + s + "*" }

    static func authorList(_ ps: [Person], _ style: String) -> String {
        if ps.isEmpty { return "" }
        func ap(_ p: Person) -> String { p.last + (p.first.isEmpty ? "" : ", " + initials(p.first)) }
        func full(_ p: Person) -> String { p.last + (p.first.isEmpty ? "" : ", " + p.first) }
        func dir(_ p: Person) -> String { (p.first.isEmpty ? "" : p.first + " ") + p.last }
        func ie(_ p: Person) -> String { (p.first.isEmpty ? "" : initials(p.first) + " ") + p.last }
        let head: [Person] = Array(ps.dropLast())
        let lastP = ps[ps.count - 1]
        switch style {
        case "apa":
            if ps.count == 1 { return ap(ps[0]) }
            if ps.count == 2 { return ap(ps[0]) + ", & " + ap(ps[1]) }
            return head.map { ap($0) }.joined(separator: ", ") + ", & " + ap(lastP)
        case "mla":
            if ps.count == 1 { return full(ps[0]) }
            if ps.count == 2 { return full(ps[0]) + ", and " + dir(ps[1]) }
            return full(ps[0]) + ", et al"
        case "ieee":
            if ps.count == 1 { return ie(ps[0]) }
            if ps.count == 2 { return ie(ps[0]) + " and " + ie(ps[1]) }
            if ps.count > 6 { return ie(ps[0]) + " et al" }
            return head.map { ie($0) }.joined(separator: ", ") + ", and " + ie(lastP)
        default:
            if ps.count == 1 { return full(ps[0]) }
            if ps.count == 2 { return full(ps[0]) + ", and " + dir(ps[1]) }
            var parts: [String] = []
            for (k, p) in head.enumerated() { parts.append(k == 0 ? full(p) : dir(p)) }
            return parts.joined(separator: ", ") + ", and " + dir(lastP)
        }
    }
}
