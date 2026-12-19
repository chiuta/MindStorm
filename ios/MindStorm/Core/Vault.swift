import Foundation

struct Backlink: Equatable { var from: String; var link: VLink }
struct VEdge: Hashable { var from: String; var to: String }
struct VGraph { var nodes: [String]; var edges: [VEdge] }
struct VHit: Equatable { var path: String; var line: Int; var snippet: String; var score: Int }

/// Indexul în memorie al unui vault de fișiere `.md` (căi relative cu `/`, terminate în `.md`).
final class Vault {
    private var src: [String: String] = [:]
    private var parsed: [String: Parsed] = [:]

    var paths: [String] { src.keys.sorted() }
    var size: Int { src.count }

    /// Fișiere ascunse (cale care începe cu „.”, de ex. `.history/…`): nu sunt note, nu intră în index, dar se păstrează și pe disc.
    private var hid: [String: String] = [:]

    private static func isHidden(_ path: String) -> Bool { path.utf8.first == 46 }

    func put(_ path: String, _ text: String) {
        if Vault.isHidden(path) { hid[path] = text; return }
        src[path] = text; parsed[path] = Md.parse(text)
    }
    func remove(_ path: String) {
        if Vault.isHidden(path) { hid[path] = nil } else { src[path] = nil; parsed[path] = nil }
    }
    func text(_ path: String) -> String? { Vault.isHidden(path) ? hid[path] : src[path] }

    /// Căile fișierelor ascunse care încep cu `prefix`, în ordine alfabetică.
    func hidden(_ prefix: String = ".") -> [String] { hid.keys.filter { $0.hasPrefix(prefix) }.sorted() }
    func info(_ path: String) -> Parsed? { parsed[path] }
    func title(_ path: String) -> String { Md.baseName(path) }

    // ---- rezolvarea legăturilor ----

    func resolve(_ target: String, from: String? = nil) -> String? {
        let t = target.trimmed.removingSuffix(".md")
        if t.isEmpty { return from }
        let tl = t.lowercased()
        let keys = paths
        if let k = keys.first(where: { $0.removingSuffix(".md").lowercased() == tl }) { return k }
        let tail = "/" + tl
        let byName = keys.filter { let p = $0.removingSuffix(".md").lowercased(); return p.hasSuffix(tail) || p == tl }
        if !byName.isEmpty {
            if let f = from {
                let dir = f.beforeLast("/", "")
                if let k = byName.first(where: { $0.beforeLast("/", "") == dir }) { return k }
            }
            return byName.min(by: { $0.count < $1.count })
        }
        return keys.first(where: { aliases($0).contains(where: { $0.lowercased() == tl }) })
    }

    func aliases(_ path: String) -> [String] {
        guard let v = parsed[path]?.props["aliases"] ?? parsed[path]?.props["alias"] else { return [] }
        if case .l(let a) = v { return a.map { $0.str } }
        return v.str.components(separatedBy: ",").map { $0.trimmed }.filter { !$0.isEmpty }
    }

    func outgoing(_ path: String) -> [VLink] { parsed[path]?.links ?? [] }

    func backlinks(_ path: String) -> [Backlink] {
        var out: [Backlink] = []
        for (p, info) in parsed where p != path {
            for l in info.links where resolve(l.target, from: p) == path { out.append(Backlink(from: p, link: l)) }
        }
        return out.sorted { ($0.from, $0.link.line) < ($1.from, $1.link.line) }
    }

    func unlinkedMentions(_ path: String) -> [String] {
        let names = ([title(path)] + aliases(path)).filter { $0.count >= 3 }
        if names.isEmpty { return [] }
        let linked = Set(backlinks(path).map { $0.from })
        let strip = RX(#"\[\[[^\]]*\]\]"#)
        return paths.filter { $0 != path && !linked.contains($0) }.filter { p in
            let m = strip.replace(Md.mask(Md.body(src[p] ?? "")), { _ in " " }).lowercased()
            return names.contains(where: { m.contains($0.lowercased()) })
        }
    }

    func unresolved() -> [String: [String]] {
        var out: [String: [String]] = [:]
        for (p, info) in parsed {
            for l in info.links where !l.target.isEmpty && resolve(l.target, from: p) == nil && !l.target.contains("://") {
                var a = out[l.target] ?? []
                if !a.contains(p) { a.append(p); a.sort() }
                out[l.target] = a
            }
        }
        return out
    }

    func orphans() -> [String] {
        var linkedTo = Set<String>()
        for (p, info) in parsed { for l in info.links { if let t = resolve(l.target, from: p), t != p { linkedTo.insert(t) } } }
        return paths.filter { p in
            !linkedTo.contains(p) && !outgoing(p).contains(where: { l in let t = resolve(l.target, from: p); return t != nil && t != p })
        }
    }

    // ---- graf ----

    func graph() -> VGraph {
        var edges: [VEdge] = []
        var seen = Set<VEdge>()
        for p in paths {
            for l in parsed[p]!.links {
                guard let t = resolve(l.target, from: p), t != p else { continue }
                let e = VEdge(from: p, to: t)
                if seen.insert(e).inserted { edges.append(e) }
            }
        }
        return VGraph(nodes: paths, edges: edges)
    }

    func localGraph(_ path: String, depth: Int = 1) -> VGraph {
        let g = graph()
        var seen = [path]
        var seenSet: Set<String> = [path]
        var frontier: Set<String> = [path]
        for _ in 0..<depth {
            var next = Set<String>()
            for e in g.edges {
                if frontier.contains(e.from), seenSet.insert(e.to).inserted { seen.append(e.to); next.insert(e.to) }
                if frontier.contains(e.to), seenSet.insert(e.from).inserted { seen.append(e.from); next.insert(e.from) }
            }
            frontier = next
        }
        return VGraph(nodes: seen, edges: g.edges.filter { seenSet.contains($0.from) && seenSet.contains($0.to) })
    }

    // ---- etichete și sarcini ----

    func tagCounts() -> [String: Int] {
        var out: [String: Int] = [:]
        for info in parsed.values {
            var all = Set<String>()
            for t in info.tags {
                var cur = ""
                for part in t.components(separatedBy: "/") { cur = cur.isEmpty ? part : cur + "/" + part; all.insert(cur) }
            }
            for t in all { out[t, default: 0] += 1 }
        }
        return out
    }

    func withTag(_ tag: String) -> [String] {
        let t = tag.removingPrefix("#").removingSuffix("/")
        return paths.filter { p in parsed[p]!.tags.contains(where: { $0 == t || $0.hasPrefix(t + "/") }) }
    }

    func tasks(open: Bool? = nil) -> [(String, VTask)] {
        paths.flatMap { p in parsed[p]!.tasks.map { (p, $0) } }.filter { open == nil || $0.1.done != open! }
    }

    // ---- căutare ----

    func search(_ query: String, limit: Int = 100) -> [VHit] {
        guard let expr = SearchParser(query).parse() else { return [] }
        var hits: [VHit] = []
        for p in paths {
            let txt = src[p]!
            if !expr.matches(self, p, txt) { continue }
            let low = expr.firstWord()?.lowercased()
            let lines = txt.lines
            var ln = 0
            if let l = low, let i = lines.firstIndex(where: { $0.lowercased().contains(l) }) { ln = i }
            let nameHit = low != nil && Md.baseName(p).lowercased().contains(low!)
            hits.append(VHit(path: p, line: ln, snippet: String((ln < lines.count ? lines[ln] : "").trimmed.prefix(160)), score: nameHit ? 2 : 1))
        }
        hits.sort { ($1.score, $0.path) < ($0.score, $1.path) }
        return Array(hits.prefix(limit))
    }

    // ---- redenumire ----

    @discardableResult
    func rename(_ old: String, _ new: String) -> Int {
        guard let text = src[old], new.hasSuffix(".md"), src[new] == nil else { return 0 }
        let oldName = Md.baseName(old), newName = Md.baseName(new)
        let oldFull = old.removingSuffix(".md")
        let unique = src.keys.filter { Md.baseName($0) == oldName }.count == 1
        var changed = 0
        remove(old)
        put(new, text)
        for p in paths {
            let before = src[p]!
            let after = rewrite(before, oldName, oldFull, newName, new.removingSuffix(".md"), unique)
            if after != before { put(p, after); changed += 1 }
        }
        return changed
    }

    private func rewrite(_ text: String, _ oldName: String, _ oldFull: String, _ newName: String, _ newFull: String, _ unique: Bool,
                         label: String? = nil, newUnique: Bool = true) -> String {
        RX(#"(!?\[\[)([^\[\]|#^\n]*)([^\[\]\n]*\]\])"#).replace(text) { g in
            let tgt = g[2].trimmed.removingSuffix(".md")
            let hit = tgt.lowercased() == oldFull.lowercased() || (unique && tgt.lowercased() == oldName.lowercased() && !tgt.contains("/"))
            if !hit { return g[0] }
            let repl = (tgt.contains("/") || !unique || !newUnique) ? newFull : newName
            var tail = g[3]
            if let l = label, !g[1].hasPrefix("!"), !tail.contains("|") { tail = tail.removingSuffix("]]") + "|" + l + "]]" }
            return g[1] + repl + tail
        }
    }

    /// Textele celorlalte note așa cum ar arăta dacă legăturile spre `old` ar duce la `new`; vault-ul rămâne neschimbat.
    /// Cu `keepLabel`, `[[Vechi]]` devine `[[Nou|Vechi]]`, ca textul să se citească la fel. Întoarce (cale, text nou) în ordinea căilor.
    func retarget(_ old: String, _ new: String, keepLabel: Bool = true) -> [(String, String)] {
        let oldName = Md.baseName(old), newName = Md.baseName(new)
        let oldFull = old.removingSuffix(".md")
        let unique = src.keys.filter { Md.baseName($0) == oldName }.count == 1
        let newUnique = src.keys.filter { Md.baseName($0) == newName && $0 != old }.count <= 1
        var out: [(String, String)] = []
        for p in paths where p != old {
            let before = src[p]!
            let after = rewrite(before, oldName, oldFull, newName, new.removingSuffix(".md"), unique,
                                label: keepLabel && oldName != newName ? oldName : nil, newUnique: newUnique)
            if after != before { out.append((p, after)) }
        }
        return out
    }

    /// Numele sub care legăturile duc la notă: calea fără .md, numele scurt dacă e unic și aliasurile.
    func linkNames(_ path: String) -> Set<String> {
        let n = Md.baseName(path)
        var out: Set<String> = [path.removingSuffix(".md")]
        if src.keys.filter({ Md.baseName($0) == n }).count == 1 { out.insert(n) }
        for a in aliases(path) { out.insert(a) }
        return out
    }

    // ---- zilnice, șabloane ----

    func dailyPath(_ date: String, folder: String = "Daily") -> String {
        (folder.isEmpty ? "" : folder.removingSuffix("/") + "/") + date + ".md"
    }

    @discardableResult
    func ensureDaily(_ date: String, folder: String = "Daily", template: String? = nil) -> String {
        let p = dailyPath(date, folder: folder)
        if src[p] == nil { put(p, applyTemplate(template ?? "# {{date}}\n\n## Tasks\n\n- [ ] \n\n## Notes\n\n", title: date, date: date)) }
        return p
    }

    func applyTemplate(_ tpl: String, title: String, date: String, time: String = "00:00") -> String {
        tpl.replacingOccurrences(of: "{{title}}", with: title).replacingOccurrences(of: "{{date}}", with: date)
            .replacingOccurrences(of: "{{time}}", with: time)
            .replacingOccurrences(of: "{{yesterday}}", with: Dates.shift(date, -1))
            .replacingOccurrences(of: "{{tomorrow}}", with: Dates.shift(date, 1))
    }

    func zettelPath(_ stamp: String, _ title: String, folder: String = "") -> String {
        (folder.isEmpty ? "" : folder.removingSuffix("/") + "/") + stamp + " " + title.trimmed + ".md"
    }

    func createMissing(folder: String = "") -> [String] {
        var made: [String] = []
        for t in unresolved().keys.sorted() {
            if t.contains("..") { continue }
            let p = (folder.isEmpty ? "" : folder.removingSuffix("/") + "/") + t.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + ".md"
            if src[p] == nil { put(p, "# \(Md.baseName(p))\n"); made.append(p) }
        }
        return made
    }

    // ---- fragmente și încorporări ----

    func section(_ path: String, _ heading: String) -> String? {
        guard let txt = src[path], let h = parsed[path]?.headings else { return nil }
        guard let i = h.firstIndex(where: { $0.text.lowercased() == heading.lowercased() }) else { return nil }
        let lines = txt.lines
        let end = h.dropFirst(i + 1).first(where: { $0.level <= h[i].level })?.line ?? lines.count
        return lines[h[i].line..<end].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func block(_ path: String, _ id: String) -> String? {
        guard let txt = src[path], let ln = parsed[path]?.blocks[id] else { return nil }
        let lines = txt.lines
        let idRe = TaskKit.Rx(TaskKit.icu("\\s\\^" + NSRegularExpression.escapedPattern(for: id) + "\\s*$"))
        // element de listă: doar elementul și subelementele lui
        if let m = TaskKit.Rx(TaskKit.icu(#"^(\s*)([-*+]|\d+[.)])\s"#)).find(lines[ln]) {
            let ind = KU.lit(m.g[1], "\t", "    ").utf16.count
            var e = ln
            while e + 1 < lines.count && !TaskKit.isBlank(lines[e + 1]) && KU.lit(TaskKit.lead(lines[e + 1]), "\t", "    ").utf16.count > ind { e += 1 }
            let first = idRe.replace(lines[ln]) { _ in "" }
            return TaskKit.trim(([first] + Array(lines[(ln + 1)..<(e + 1)])).joined(separator: "\n"))
        }
        var s = ln
        while s > 0 && !TaskKit.isBlank(lines[s - 1]) { s -= 1 }
        let joined = lines[s...ln].joined(separator: "\n")
        return TaskKit.trim(idRe.replace(joined) { _ in "" })
    }

    func embed(_ link: VLink, from: String) -> String {
        guard let p = resolve(link.target, from: from) else { return "" }
        if let h = link.heading { return section(p, h) ?? "" }
        if let b = link.block { return block(p, b) ?? "" }
        return Md.body(src[p] ?? "").trimmed
    }

    private static let wsRun = TaskKit.Rx(TaskKit.S + "+")

    /// `split(Regex("\\s+")).count { it.isNotBlank() }` din Kotlin: separatorii sunt spațiile ASCII (Java `\s`), „gol” = doar spații Unicode.
    func words(_ path: String) -> Int {
        Vault.wsRun.split(Md.body(src[path] ?? "")).filter { !TaskKit.isBlank($0) }.count
    }
}

enum Dates {
    static func leap(_ y: Int) -> Bool { (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 }
    static func dim(_ y: Int, _ m: Int) -> Int { [31, leap(y) ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][m - 1] }

    static func shift(_ date: String, _ days: Int) -> String {
        let p = date.components(separatedBy: "-")
        guard p.count == 3, var y = Int(p[0]), var m = Int(p[1]), var d = Int(p[2]) else { return date }
        var n = days
        while n > 0 { d += 1; if d > dim(y, m) { d = 1; m += 1; if m > 12 { m = 1; y += 1 } }; n -= 1 }
        while n < 0 { d -= 1; if d < 1 { m -= 1; if m < 1 { m = 12; y -= 1 }; d = dim(y, m) }; n += 1 }
        return String(format: "%04d-%02d-%02d", y, m, d)
    }
}

// ---------------------------------------------------------------------------------------------

indirect enum VQ {
    case and([VQ]), or([VQ]), not(VQ), word(String), regex(NSRegularExpression), field(String, String)

    func firstWord() -> String? {
        switch self {
        case .and(let a), .or(let a): return a.compactMap { $0.firstWord() }.first
        case .word(let w): return w
        default: return nil
        }
    }

    func matches(_ v: Vault, _ path: String, _ text: String) -> Bool {
        switch self {
        case .and(let a): return a.allSatisfy { $0.matches(v, path, text) }
        case .or(let a): return a.contains { $0.matches(v, path, text) }
        case .not(let q): return !q.matches(v, path, text)
        case .word(let w): return text.range(of: w, options: .caseInsensitive) != nil || Md.baseName(path).range(of: w, options: .caseInsensitive) != nil
        case .regex(let re): return re.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) != nil
        case .field(let key, let value):
            guard let info = v.info(path) else { return false }
            func has(_ s: String, _ w: String) -> Bool { s.range(of: w, options: .caseInsensitive) != nil }
            switch key {
            case "tag": return v.withTag(value).contains(path)
            case "path": return has(path, value)
            case "file": return has(Md.baseName(path), value)
            case "content": return has(Md.body(text), value)
            case "line": return text.lines.contains { l in value.split(separator: " ").allSatisfy { has(l, String($0)) } }
            case "section": return info.headings.contains { has($0.text, value) }
            case "task": return info.tasks.contains { has($0.text, value) }
            case "task-todo": return info.tasks.contains { !$0.done && has($0.text, value) }
            case "task-done": return info.tasks.contains { $0.done && has($0.text, value) }
            case "prop":
                let k = value.before("=").before(":").trimmed
                let want = value.contains("=") ? value.after("=").trimmed : (value.contains(":") ? value.after(":").trimmed : "")
                guard let got = info.props[k] else { return false }
                return want.isEmpty || got.items.contains { $0.lowercased() == want.lowercased() }
            default: return has(text, key + ":" + value)
            }
        }
    }
}

final class SearchParser {
    private var toks: [String]
    private var i = 0
    private static let fields: Set<String> = ["tag", "path", "file", "content", "line", "section", "task", "task-todo", "task-done", "prop"]

    init(_ s: String) { toks = SearchParser.tokenize(s) }

    func parse() -> VQ? { toks.isEmpty ? nil : orExpr() }

    private func orExpr() -> VQ {
        var parts = [andExpr()]
        while i < toks.count && toks[i] == "OR" { i += 1; parts.append(andExpr()) }
        return parts.count == 1 ? parts[0] : .or(parts)
    }

    private func andExpr() -> VQ {
        var parts: [VQ] = []
        while i < toks.count && toks[i] != "OR" && toks[i] != ")" { parts.append(atom()) }
        return parts.count == 1 ? parts[0] : .and(parts)
    }

    private func atom() -> VQ {
        var t = toks[i]; i += 1
        if t == "(" { let q = orExpr(); if i < toks.count && toks[i] == ")" { i += 1 }; return q }
        if t.hasPrefix("-") && t.count > 1 { i -= 1; toks[i] = String(t.dropFirst()); return .not(atom()) }
        if t.count > 2 && t.hasPrefix("/") && t.hasSuffix("/") {
            if let re = try? NSRegularExpression(pattern: String(t.dropFirst().dropLast()), options: .caseInsensitive) { return .regex(re) }
            return .word(t)
        }
        if let c = t.firstIndex(of: ":"), c != t.startIndex, SearchParser.fields.contains(String(t[..<c])) {
            var v = String(t[t.index(after: c)...])
            if v.count >= 2 && v.hasPrefix("\"") && v.hasSuffix("\"") { v = String(v.dropFirst().dropLast()) }
            if v.hasPrefix("(") && v.hasSuffix(")") { v = String(v.dropFirst().dropLast()) }
            return .field(String(t[..<c]), v)
        }
        if t.count >= 2 && t.hasPrefix("\"") && t.hasSuffix("\"") { t = String(t.dropFirst().dropLast()) }
        return .word(t)
    }

    private static func tokenize(_ s: String) -> [String] {
        var out: [String] = []
        var sb = ""
        var quote = false
        var paren = 0
        func flush() { if !sb.isEmpty { out.append(sb); sb = "" } }
        for ch in s {
            if ch == "\"" { quote.toggle(); sb.append(ch) }
            else if quote { sb.append(ch) }
            else if ch == "(" && sb.isEmpty { out.append("(") }
            else if ch == "(" { paren += 1; sb.append(ch) }
            else if ch == ")" && paren > 0 { paren -= 1; sb.append(ch) }
            else if ch == ")" { flush(); out.append(")") }
            else if ch.isWhitespace && paren == 0 { flush() }
            else { sb.append(ch) }
        }
        flush()
        return out
    }
}
