import Foundation

// Portul Swift al Props.kt (obiectele Props și Hooks): editarea proprietăților din front matter, acțiuni la salvare.

/// Editarea proprietăților din front matter, păstrând restul textului neatins.
enum Props {
    private static let rePlain = RX(#"^[\p{L}\p{N}_./#\-][\p{L}\p{N}_./# \-]*$"#)
    private static let reDate = RX(#"^[0-9]{4}-[0-9]{2}-[0-9]{2}([T ][0-9]{2}:[0-9]{2}(:[0-9]{2})?)?$"#)
    private static let reCont = RX("^" + KU.WS + "+-" + KU.WS + "|^-" + KU.WS + "|^" + KU.WS + "+" + KU.NWS)
    private static let reOtherKey = RX("^[^" + KU.WSC + "#][^:]*:(" + KU.WS + "|$)")

    /// Valoare YAML sigură: text simplu dacă se poate, altfel între ghilimele.
    static func scalar(_ s: String) -> String {
        let v = s.trimmed
        let reserved: Set<String> = ["true", "false", "null", "yes", "no"]
        let num: Bool = KU.toDouble(v) != nil
        let plain: Bool = rePlain.full(v) != nil && !reserved.contains(KU.lower(v)) && !num
        let date: Bool = reDate.full(v) != nil
        if v.isEmpty { return "\"\"" }
        if plain || date || num || v == "true" || v == "false" { return v }
        return "\"" + KU.lit(KU.lit(v, "\\", "\\\\"), "\"", "\\\"") + "\""
    }

    static func list(_ items: [String]) -> String { "[" + items.map { scalar($0) }.joined(separator: ", ") + "]" }

    /// Liniile (de la 1 până înainte de al doilea marcaj) dintre `---`; `last` poate fi `first - 1` pentru un bloc gol.
    private static func range(_ lines: [String]) -> (first: Int, last: Int)? {
        if lines.isEmpty || lines[0].trimmed != "---" { return nil }
        var i = 1
        while i < lines.count {
            let t = lines[i].trimmed
            if t == "---" || t == "..." { return (1, i - 1) }
            i += 1
        }
        return nil
    }

    private static func keyLine(_ l: String, _ key: String) -> Bool {
        RX("^" + NSRegularExpression.escapedPattern(for: key) + KU.WS + "*:(" + KU.WS + "|$)").test(l)
    }

    /// Cheia într-un bloc: linia ei plus elementele de listă care o urmează.
    private static func span(_ lines: [String], _ r: (first: Int, last: Int), _ key: String) -> (first: Int, last: Int)? {
        var i = r.first
        while i <= r.last {
            if keyLine(lines[i], key) {
                var j = i
                while j + 1 <= r.last && reCont.test(lines[j + 1]) && !reOtherKey.test(lines[j + 1]) { j += 1 }
                return (i, j)
            }
            i += 1
        }
        return nil
    }

    /// Scrie cheia cu valoarea YAML dată; creează front matter-ul dacă lipsește.
    static func set(_ text: String, _ key: String, _ value: String) -> String {
        let lines: [String] = text.components(separatedBy: "\n")
        guard let r = range(lines) else { return "---\n" + key + ": " + value + "\n---\n" + text }
        var out: [String] = []
        if let sp = span(lines, r, key) {
            out.append(contentsOf: lines[0..<sp.first])
            out.append(key + ": " + value)
            out.append(contentsOf: lines[(sp.last + 1)...])
        } else {
            out.append(contentsOf: lines[0..<(r.last + 1)])
            out.append(key + ": " + value)
            out.append(contentsOf: lines[(r.last + 1)...])
        }
        return out.joined(separator: "\n")
    }

    static func remove(_ text: String, _ key: String) -> String {
        let lines: [String] = text.components(separatedBy: "\n")
        guard let r = range(lines), let sp = span(lines, r, key) else { return text }
        var out: [String] = []
        out.append(contentsOf: lines[0..<sp.first])
        out.append(contentsOf: lines[(sp.last + 1)...])
        if out.count >= 2 && out[0].trimmed == "---" && (out[1].trimmed == "---" || out[1].trimmed == "...") {
            out.removeFirst()
            out.removeFirst()
        }
        return out.joined(separator: "\n")
    }

    static func rename(_ text: String, _ old: String, _ new: String) -> String {
        var lines: [String] = text.components(separatedBy: "\n")
        guard let r = range(lines) else { return text }
        var i = r.first
        while i <= r.last {
            if keyLine(lines[i], old) {
                let ch = Array(lines[i])
                lines[i] = new + KU.sub(ch, KU.indexOfChar(lines[i], ":"), ch.count)
                break
            }
            i += 1
        }
        return lines.joined(separator: "\n")
    }

    /// Valorile unei chei de tip listă (etichete, aliasuri), indiferent de forma în care sunt scrise.
    static func items(_ text: String, _ key: String) -> [String] {
        guard let v = Md.frontmatter(text).0[key] else { return [] }
        if case .l(let a) = v { return a.map { $0.str } }
        return v.str.components(separatedBy: ",").map { $0.trimmed }.filter { !$0.isEmpty }
    }

    private static func eqIC(_ a: String, _ b: String) -> Bool { a.lowercased() == b.lowercased() }

    static func addItem(_ text: String, _ key: String, _ item: String) -> String {
        let cur = items(text, key)
        if cur.contains(where: { eqIC($0, item) }) { return text }
        return set(text, key, list(cur + [item]))
    }

    static func removeItem(_ text: String, _ key: String, _ item: String) -> String {
        let cur = items(text, key)
        if !cur.contains(where: { eqIC($0, item) }) { return text }
        let rest = cur.filter { !eqIC($0, item) }
        return rest.isEmpty ? remove(text, key) : set(text, key, list(rest))
    }
}

/// Ce se întâmplă automat la salvare, după opțiunile pornite. `old` = textul de dinainte (nil pentru o notă nouă).
enum Hooks {
    static func beforeSave(_ path: String, _ text: String, _ old: String?, _ opts: Options, _ today: String) -> String {
        if !path.hasSuffix(".md") || path.hasPrefix(".") { return text }
        var t = text
        if opts.on("lint_save") { t = TextOps.lint(t) }
        if old == nil && opts.on("created") && Md.frontmatter(t).0["created"] == nil { t = Props.set(t, "created", today) }
        if opts.on("modified") && !KU.isBlank(t) && (old == nil || old != text) {
            if Md.frontmatter(t).0["modified"]?.str != today { t = Props.set(t, "modified", today) }
        }
        return t
    }
}
