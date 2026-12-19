import Foundation

// Portul Swift al nucleului Vault (la fel ca app/.../core/vault/Md.kt). Aceleași reguli, aceleași teste.

extension String {
    func before(_ c: String) -> String { if let r = range(of: c) { return String(self[..<r.lowerBound]) }; return self }
    func after(_ c: String, _ def: String? = nil) -> String { if let r = range(of: c) { return String(self[r.upperBound...]) }; return def ?? self }
    func beforeLast(_ c: String, _ def: String? = nil) -> String { if let r = range(of: c, options: .backwards) { return String(self[..<r.lowerBound]) }; return def ?? self }
    func afterLast(_ c: String) -> String { if let r = range(of: c, options: .backwards) { return String(self[r.upperBound...]) }; return self }
    func removingSuffix(_ s: String) -> String { hasSuffix(s) ? String(dropLast(s.count)) : self }
    func removingPrefix(_ s: String) -> String { hasPrefix(s) ? String(dropFirst(s.count)) : self }
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var lines: [String] { components(separatedBy: "\n") }
}

/// Împachetare mică peste NSRegularExpression: grupurile întorc "" când lipsesc.
struct RX {
    let re: NSRegularExpression
    init(_ p: String, _ o: NSRegularExpression.Options = []) { re = try! NSRegularExpression(pattern: p, options: o) }

    private func groups(_ m: NSTextCheckingResult, _ ns: NSString) -> [String] {
        (0..<m.numberOfRanges).map { i in let r = m.range(at: i); return r.location == NSNotFound ? "" : ns.substring(with: r) }
    }
    func all(_ s: String) -> [[String]] {
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { groups($0, ns) }
    }
    func first(_ s: String) -> [String]? { all(s).first }
    func test(_ s: String) -> Bool { first(s) != nil }
    /// Potrivire pe tot șirul.
    func full(_ s: String) -> [String]? {
        guard let g = first(s), g[0] == s else { return nil }
        return g
    }
    func replace(_ s: String, _ f: ([String]) -> String) -> String {
        let ns = s as NSString
        var out = ""
        var last = 0
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            out += f(groups(m, ns))
            last = m.range.location + m.range.length
        }
        out += ns.substring(from: last)
        return out
    }
}

struct VLink: Equatable {
    var target: String
    var heading: String? = nil
    var block: String? = nil
    var alias: String? = nil
    var embed = false
    var line = 0
}

struct VTask: Equatable {
    var line: Int
    var text: String
    var status: Character
    var due: String? = nil
    var done: Bool { status == "x" || status == "X" }
}

struct VHeading: Equatable { var level: Int; var text: String; var line: Int }

/// Valoare de proprietate (frontmatter).
enum PV: Equatable {
    case s(String), n(Double), b(Bool), l([PV])
    var str: String {
        switch self {
        case .s(let x): return x
        case .b(let x): return x ? "true" : "false"
        case .n(let x): return x == x.rounded() && abs(x) < 1e15 ? String(Int64(x)) : String(x)
        case .l(let a): return a.map { $0.str }.joined(separator: ", ")
        }
    }
    var items: [String] { if case .l(let a) = self { return a.map { $0.str } }; return [str] }
}

struct Parsed {
    var props: [String: PV]
    var bodyLine: Int
    var links: [VLink]
    var tags: Set<String>
    /// Aceleași etichete în ordinea inserării (`LinkedHashSet` din Kotlin): întâi cele din text, apoi cele din proprietăți.
    var tagOrder: [String] = []
    var tasks: [VTask]
    var headings: [VHeading]
    var blocks: [String: Int]
}

enum Md {
    static let wiki = RX(#"(!?)\[\[([^\[\]\n]+)\]\]"#)
    static let mdLink = RX(#"(!?)\[([^\]\n]*)\]\(([^)\s]+)\)"#)
    static let tag = RX(#"(?<![\p{L}\p{N}_/&#\\])#([\p{L}\p{N}_\-/]*\p{L}[\p{L}\p{N}_\-/]*)"#)
    static let task = RX(#"^\s*[-*+]\s+\[(.)\]\s+(.*)$"#)
    static let head = RX(#"^(#{1,6})\s+(.*?)(?:\s+#+)?\s*$"#)
    static let blockId = RX(#"\s\^([A-Za-z0-9\-]+)\s*$"#)
    static let due = RX(#"(?:📅|due::?)\s*(\d{4}-\d{2}-\d{2})"#)

    static func frontmatter(_ text: String) -> ([String: PV], Int) {
        let lines = text.lines
        if lines.isEmpty || lines[0].trimmed != "---" { return ([:], 0) }
        var end = -1
        for i in 1..<max(lines.count, 1) where i < lines.count {
            if lines[i].trimmed == "---" || lines[i].trimmed == "..." { end = i; break }
        }
        if end < 0 { return ([:], 0) }
        return (parseProps(Array(lines[1..<end])), end + 1)
    }

    static func scalar(_ s: String) -> PV {
        let v = s.trimmed
        if v.count >= 2, (v.hasPrefix("\"") && v.hasSuffix("\"")) || (v.hasPrefix("'") && v.hasSuffix("'")) { return .s(String(v.dropFirst().dropLast())) }
        if v == "true" { return .b(true) }
        if v == "false" { return .b(false) }
        if RX(#"^-?\d+(\.\d+)?$"#).test(v), let d = Double(v) { return .n(d) }
        return .s(v)
    }

    private static let wikiTok = RX(#"\[\[[^\[\]\n]+\]\]"#)

    /// Valoare formată doar din `[[legături]]` (scrise fără ghilimele, cu sau fără virgule): lista lor; altfel nil.
    private static func wikiOnly(_ rest: String) -> [String]? {
        let toks = wikiTok.all(rest).map { $0[0] }
        if toks.isEmpty { return nil }
        return TaskKit.isBlank(wikiTok.replace(rest) { _ in "" }.replacingOccurrences(of: ",", with: "")) ? toks : nil
    }

    static func parseProps(_ lines: [String]) -> [String: PV] {
        var out: [String: PV] = [:]
        var key: String? = nil
        for raw in lines {
            if raw.trimmed.isEmpty || raw.trimmingCharacters(in: .whitespaces).hasPrefix("#") { continue }
            let item = RX(#"^\s+-\s+(.*)$"#).full(raw) ?? RX(#"^-\s+(.*)$"#).full(raw)
            if let item = item, let k = key {
                var cur: [PV] = []
                if case .l(let a)? = out[k] { cur = a }
                cur.append(scalar(item[1]))
                out[k] = .l(cur)
                continue
            }
            guard let i = raw.firstIndex(of: ":"), i != raw.startIndex else { continue }
            let k = String(raw[..<i]).trimmed
            let rest = String(raw[raw.index(after: i)...]).trimmed
            key = k
            if rest.isEmpty { out[k] = .l([]) }
            else if let t = wikiOnly(rest) { out[k] = t.count == 1 ? .s(t[0]) : .l(t.map { PV.s($0) }) }
            else if rest.hasPrefix("[") && rest.hasSuffix("]") {
                out[k] = .l(String(rest.dropFirst().dropLast()).components(separatedBy: ",").map { $0.trimmed }.filter { !$0.isEmpty }.map { scalar($0) })
            } else { out[k] = scalar(rest) }
        }
        for (k, v) in out { if case .l(let a) = v, a.isEmpty { out[k] = .s("") } }
        return out
    }

    /// Înlocuiește cu spații codul, comentariile %%…%%, păstrând liniile.
    static func mask(_ text: String) -> String {
        var out: [String] = []
        var fence = false
        var comment = false
        for line in text.lines {
            let tl = line.trimmingCharacters(in: .whitespaces)
            if tl.hasPrefix("```") || tl.hasPrefix("~~~") { fence.toggle(); out.append(String(repeating: " ", count: line.count)); continue }
            if fence { out.append(String(repeating: " ", count: line.count)); continue }
            let ch = Array(line)
            var sb = ""
            var i = 0
            while i < ch.count {
                let two = i + 1 < ch.count && ch[i] == "%" && ch[i + 1] == "%"
                if comment {
                    if two { comment = false; sb += "  "; i += 2 } else { sb += " "; i += 1 }
                } else if two { comment = true; sb += "  "; i += 2 }
                else if ch[i] == "`" {
                    var j = i + 1
                    while j < ch.count && ch[j] != "`" { j += 1 }
                    if j >= ch.count { sb.append(ch[i]); i += 1 } else { sb += String(repeating: " ", count: j - i + 1); i = j + 1 }
                } else { sb.append(ch[i]); i += 1 }
            }
            out.append(sb)
        }
        return out.joined(separator: "\n")
    }

    static func parse(_ text: String) -> Parsed {
        let (props, start) = frontmatter(text)
        let masked = mask(text).lines
        let raw = text.lines
        var links: [VLink] = [], tasks: [VTask] = [], heads: [VHeading] = []
        var tags = Set<String>()
        var tagOrder: [String] = []
        func addTag(_ t: String) {
            var x = t
            while x.hasSuffix("/") { x.removeLast() }
            if tags.insert(x).inserted { tagOrder.append(x) }
        }
        var blocks: [String: Int] = [:]
        var n = start
        while n < masked.count {
            let m = masked[n]
            for w in wiki.all(m) { links.append(wikiLink(w[2], w[1] == "!", n)) }
            for l in mdLink.all(m) {
                let t = l[3]
                if t.contains("://") || t.hasPrefix("mailto:") || t.hasPrefix("#") { continue }
                let dec = t.replacingOccurrences(of: "%20", with: " ")
                let hasHash = dec.contains("#")
                let path = (hasHash ? dec.before("#") : dec).removingSuffix(".md")
                let h = hasHash ? dec.after("#") : ""
                links.append(VLink(target: path, heading: h.isEmpty ? nil : h, block: nil, alias: l[2].isEmpty ? nil : l[2], embed: l[1] == "!", line: n))
            }
            let hm = head.full(m)
            if hm == nil { for t in tag.all(m) { addTag(t[1]) } }
            if let t = task.full(m) {
                let txt = raw[n].after("]").trimmed
                tasks.append(VTask(line: n, text: txt, status: t[1].first ?? " ", due: due.first(txt)?[1]))
            }
            if let h = hm { heads.append(VHeading(level: h[1].count, text: h[2].trimmed, line: n)) }
            if let b = blockId.first(m) { blocks[b[1]] = n }
            n += 1
        }
        if let v = props["tags"] ?? props["tag"] {
            let list: [String]
            if case .l(let a) = v { list = a.map { $0.str } } else { list = v.str.components(separatedBy: CharacterSet(charactersIn: ", ")) }
            for t in list.map({ $0.trimmed.removingPrefix("#") }) where !t.isEmpty { addTag(t) }
        }
        return Parsed(props: props, bodyLine: start, links: links, tags: tags, tagOrder: tagOrder, tasks: tasks, headings: heads, blocks: blocks)
    }

    static func wikiLink(_ inner: String, _ embed: Bool, _ line: Int) -> VLink {
        let hasBar = inner.contains("|")
        let alias: String? = hasBar ? (inner.after("|").trimmed.isEmpty ? nil : inner.after("|").trimmed) : nil
        let core = hasBar ? inner.before("|") : inner
        var target = (core.contains("#") ? core.before("#") : core).trimmed
        var heading: String? = nil, block: String? = nil
        if core.contains("#") {
            let rest = core.after("#").trimmed
            if rest.hasPrefix("^") { block = String(rest.dropFirst()) } else { heading = rest.isEmpty ? nil : rest }
        } else if target.contains("^") {
            block = target.after("^"); target = target.before("^").trimmed
        }
        return VLink(target: target.removingSuffix(".md"), heading: heading, block: block, alias: alias, embed: embed, line: line)
    }

    static func body(_ text: String) -> String {
        let (_, start) = frontmatter(text)
        return text.lines.dropFirst(start).joined(separator: "\n")
    }

    static func baseName(_ path: String) -> String { path.afterLast("/").removingSuffix(".md") }
}
