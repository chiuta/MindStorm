import Foundation

// Portul Swift al Fields.kt: câmpurile unei note, pentru vederi, formule și interogări — proprietățile din front matter,
// câmpurile din text (`cheie:: valoare`, `[cheie:: valoare]`, `(cheie:: valoare)`) și câmpurile `file.*`.
// Valorile Kotlin `Any?` (Double, Boolean, String, List, null) sunt aici `FV`; ordinea cheilor (LinkedHashMap) o păstrează `FMap`.
// Textele se taie și se măsoară pe unități UTF-16, ca în Kotlin; regexurile au clasele Java (TaskKit.S, TaskKit.DOT).

/// Valoare dinamică (Kotlin `Any?`): nul, text, număr, adevărat/fals sau listă (care poate conține nuluri).
enum FV: Equatable {
    case null
    case s(String)
    case n(Double)
    case b(Bool)
    case l([FV])

    static func from(_ p: PV) -> FV {
        switch p {
        case .s(let x): return .s(x)
        case .n(let x): return .n(x)
        case .b(let x): return .b(x)
        case .l(let a): return .l(a.map { FV.from($0) })
        }
    }

    /// Ca valoare de proprietate: nil pentru nul; nulurile din liste se pierd.
    var pv: PV? {
        switch self {
        case .null: return nil
        case .s(let x): return .s(x)
        case .n(let x): return .n(x)
        case .b(let x): return .b(x)
        case .l(let a): return .l(a.compactMap { $0.pv })
        }
    }

    var isNull: Bool { if case .null = self { return true }; return false }

    /// `toString()` din Kotlin: „10.0”, „[a, b]”, „null”.
    var kstr: String {
        switch self {
        case .null: return "null"
        case .s(let x): return x
        case .n(let x): return KA.dstr(x)
        case .b(let x): return x ? "true" : "false"
        case .l(let a): return "[" + a.map { $0.kstr }.joined(separator: ", ") + "]"
        }
    }
}

/// Hartă cu ordinea inserării (ca `LinkedHashMap<String, Any?>`); cheile se compară exact, pe unități UTF-16.
struct FMap {
    private(set) var keys: [String] = []
    private var d: [TaskKit.K16: FV] = [:]

    subscript(_ k: String) -> FV? {
        get { d[TaskKit.K16(k)] }
        set {
            let id = TaskKit.K16(k)
            if let v = newValue {
                if d[id] == nil { keys.append(k) }
                d[id] = v
            } else if d[id] != nil {
                d[id] = nil
                keys.removeAll { TaskKit.eq($0, k) }
            }
        }
    }

    func has(_ k: String) -> Bool { d[TaskKit.K16(k)] != nil }
    var isEmpty: Bool { keys.isEmpty }
    var pairs: [(String, FV)] { keys.map { ($0, d[TaskKit.K16($0)] ?? .null) } }
}

enum Fields {
    private static let S = TaskKit.S
    private static let whole = TaskKit.Rx(S + "*(?:[-*+]" + S + "+)?([\\p{L}\\p{N}_][\\p{L}\\p{N}_ \\-]*?)::" + S + "*(" + TaskKit.DOT + "*?)" + S + "*")
    private static let bracket = TaskKit.Rx("[\\[(]([\\p{L}\\p{N}_][\\p{L}\\p{N}_ \\-]*?)::" + S + "*([^\\])]*?)" + S + "*[\\])]")
    static let wiki = TaskKit.Rx("\\[\\[([^\\[\\]|#^\\n]+)(?:#[^\\[\\]|\\n]*)?(?:\\|[^\\[\\]\\n]*)?\\]\\]")
    private static let dateStart = TaskKit.Rx("^[0-9]{4}-[0-9]{2}-[0-9]{2}")
    private static let dateFull = TaskKit.Rx("[0-9]{4}-[0-9]{2}-[0-9]{2}")
    private static let reNum = TaskKit.Rx("-?[0-9]+(\\.[0-9]+)?")

    /// Valoarea tipată a unui text: număr, adevărat/fals, listă (separată prin virgule), altfel text; gol = nul.
    static func value(_ raw: String) -> FV {
        let v = KA.trim(raw)
        if v.isEmpty { return .null }
        let parts = splitTop(v)
        if parts.count > 1 { return .l(parts.map { single($0) }) }
        return single(v)
    }

    private static func single(_ s: String) -> FV {
        let v = KA.trim(s)
        let u = Array(v.utf16)
        if u.count >= 2 && ((u[0] == 34 && u[u.count - 1] == 34) || (u[0] == 39 && u[u.count - 1] == 39)) {
            return .s(String(decoding: u[1..<(u.count - 1)], as: UTF16.self))
        }
        if v == "true" { return .b(true) }
        if v == "false" { return .b(false) }
        if reNum.entire(v) != nil, let d = Double(v) { return .n(d) }
        return .s(v)
    }

    /// Împarte la virgule care nu sunt în `[[ ]]` sau între ghilimele.
    static func splitTop(_ s: String) -> [String] {
        let u = Array(s.utf16)
        var out: [String] = []
        var cur: [UInt16] = []
        var depth = 0
        var q: UInt16 = 32
        var i = 0
        func flush() { out.append(KA.trim(String(decoding: cur, as: UTF16.self))); cur = [] }
        while i < u.count {
            let c = u[i]
            if q != 32 { cur.append(c); if c == q { q = 32 } }
            else if c == 34 || c == 39 { q = c; cur.append(c) }
            else if c == 91 && i + 1 < u.count && u[i + 1] == 91 { depth += 1; cur.append(91); cur.append(91); i += 1 }
            else if c == 93 && i + 1 < u.count && u[i + 1] == 93 && depth > 0 { depth -= 1; cur.append(93); cur.append(93); i += 1 }
            else if c == 44 && depth == 0 { flush() }
            else { cur.append(c) }
            i += 1
        }
        flush()
        return out.filter { !$0.isEmpty }
    }

    /// Cheile din front matter în ordinea în care apar (ca `LinkedHashMap` din `Md.parseProps`).
    static func propKeys(_ t: String) -> [String] {
        let start = Md.frontmatter(t).1
        if start < 2 { return [] }
        let lines = Array(TaskKit.nl(t)[1..<(start - 1)])
        var key: String? = nil
        var out: [String] = []
        for raw in lines {
            if raw.trimmed.isEmpty || raw.trimmingCharacters(in: .whitespaces).hasPrefix("#") { continue }
            let item = RX(#"^\s+-\s+(.*)$"#).full(raw) ?? RX(#"^-\s+(.*)$"#).full(raw)
            if item != nil && key != nil { continue }
            guard let i = raw.firstIndex(of: ":"), i != raw.startIndex else { continue }
            let k = String(raw[..<i]).trimmed
            key = k
            if !out.contains(where: { TaskKit.eq($0, k) }) { out.append(k) }
        }
        return out
    }

    /// Proprietățile notei, în ordinea din front matter.
    static func propList(_ v: Vault, _ p: String) -> [(String, PV)] {
        guard let props = v.info(p)?.props else { return [] }
        var out: [(String, PV)] = []
        var seen = Set<TaskKit.K16>()
        if let t = v.text(p) {
            for k in propKeys(t) { if let x = props[k], seen.insert(TaskKit.K16(k)).inserted { out.append((k, x)) } }
        }
        for k in props.keys.sorted(by: { KA.cmp($0, $1) < 0 }) where seen.insert(TaskKit.K16(k)).inserted { out.append((k, props[k]!)) }
        return out
    }

    /// Proprietățile și câmpurile din text ale unei note.
    static func all(_ v: Vault, _ p: String) -> FMap {
        var m = FMap()
        for (k, x) in propList(v, p) { m[k] = FV.from(x) }
        guard let t = v.text(p) else { return m }
        if !KA.has(t, "::") { return m }
        let start = Md.frontmatter(t).1
        var sk: [String] = []
        var sl: [[FV]] = []
        var si: [TaskKit.K16: Int] = [:]
        func add(_ k: String, _ raw: String) {
            let key = KA.trim(k)
            if key.isEmpty { return }
            let x = value(raw)
            if x.isNull { return }
            let id = TaskKit.K16(key)
            var idx = sk.count
            if let j = si[id] { idx = j } else { si[id] = idx; sk.append(key); sl.append([]) }
            if case .l(let a) = x { sl[idx].append(contentsOf: a) } else { sl[idx].append(x) }
        }
        let lines = TaskKit.nl(Md.mask(t))
        var i = start
        while i < lines.count {
            let line = lines[i]
            i += 1
            if !KA.has(line, "::") { continue }
            if let w = whole.entire(line) { add(w[1], w[2]); continue }
            for b in bracket.findAll(line) { add(b.g[1], b.g[2]) }
        }
        for (j, k) in sk.enumerated() where !m.has(k) { m[k] = sl[j].count == 1 ? sl[j][0] : .l(sl[j]) }
        return m
    }

    /// Valoarea câmpului `name` al notei `p`, folosind (opțional) o hartă deja calculată pentru acea notă.
    static func get(_ v: Vault, _ p: String, _ name: String, _ own: FMap? = nil) -> FV {
        let n = KA.trim(name)
        if TaskKit.eqIC(TaskKit.take(n, 5), "file.") { return file(v, p, KU.lower(TaskKit.sub(n, 5))) }
        let m = own ?? all(v, p)
        if let x = m[n] { return x }
        for (k, x) in m.pairs where TaskKit.eqIC(k, n) { return x }
        return .null
    }

    static func distinct(_ a: [String]) -> [String] {
        var seen = Set<TaskKit.K16>()
        return a.filter { seen.insert(TaskKit.K16($0)).inserted }
    }

    private static func file(_ v: Vault, _ p: String, _ key: String) -> FV {
        switch key {
        case "name": return .s(Md.baseName(p))
        case "path": return .s(p)
        case "folder": return .s(p.beforeLast("/", ""))
        case "ext": return .s("md")
        case "tags":
            guard let i = v.info(p) else { return .null }
            return .l(i.tags.sorted { KA.cmp($0, $1) < 0 }.map { FV.s($0) })
        case "links", "outlinks": return .l(distinct(v.outgoing(p).map { $0.target }).map { FV.s($0) })
        case "inlinks", "backlinks": return .l(distinct(v.backlinks(p).map { Md.baseName($0.from) }).map { FV.s($0) })
        case "aliases": return .l(v.aliases(p).map { FV.s($0) })
        case "words": return .n(Double(v.words(p)))
        case "size": return .n(Double(TaskKit.len(v.text(p) ?? "")))
        case "tasks": return .n(Double(v.info(p)?.tasks.count ?? 0))
        case "tasks_open": return .n(Double(v.info(p)?.tasks.filter { !$0.done }.count ?? 0))
        case "headings": return .n(Double(v.info(p)?.headings.count ?? 0))
        case "day":
            let b = Md.baseName(p)
            return dateFull.entire(b) != nil ? .s(b) : .null
        default: return .null
        }
    }

    /// Notele către care duce o valoare: fiecare `[[legătură]]` din text sau din elementele unei liste, rezolvată în vault.
    static func links(_ v: Vault, _ x: FV, _ from: String? = nil) -> [String] {
        var out: [String] = []
        func scan(_ o: FV) {
            switch o {
            case .null: break
            case .l(let a): a.forEach { scan($0) }
            default:
                for m in wiki.findAll(o.kstr) {
                    if let r = v.resolve(KA.trim(m.g[1]), from: from), !out.contains(where: { TaskKit.eq($0, r) }) { out.append(r) }
                }
            }
        }
        scan(x)
        return out
    }

    /// Textul unei valori pentru celule: număr întreg fără „.0”, liste cu virgule, `[[Notă|alias]]` ca „alias”.
    static func show(_ x: FV) -> String {
        switch x {
        case .null: return ""
        case .n(let d): return num(d)
        case .b(let b): return b ? "true" : "false"
        case .l(let a): return a.map { show($0) }.joined(separator: ", ")
        case .s(let s): return unwiki(s)
        }
    }

    /// La fel pentru o valoare de proprietate (de ex. din `Parsed.props`).
    static func showPV(_ p: PV?) -> String { show(p.map { FV.from($0) } ?? .null) }

    static func num(_ d: Double) -> String {
        if d == d.rounded(.down) && !d.isInfinite && abs(d) < 1e15 { return String(Int64(d)) }
        let r = Double(KA.mathRound(d * 1e6)) / 1e6
        if r == r.rounded(.down) { return String(KA.mathRound(r)) }
        return KA.dstr(r)
    }

    private static func unwiki(_ s: String) -> String {
        if !KA.has(s, "[[") { return s }
        return wiki.replace(s) { h in
            let alias = h.value.after("|", "").removingSuffix("]]")
            return alias.isEmpty ? KA.trim(h.g[1]) : alias
        }
    }

    static func isDate(_ x: FV) -> Bool {
        if case .s(let s) = x { return dateStart.has(s) }
        return false
    }

    /// Primele 10 caractere dacă valoarea începe cu o dată `AAAA-LL-ZZ`.
    static func date(_ x: FV) -> String? {
        guard case .s(let s) = x else { return nil }
        let t = KA.trim(s)
        if !dateStart.has(t) { return nil }
        let d = TaskKit.take(t, 10)
        return DateX.parse(d) != nil ? d : nil
    }

    static func number(_ x: FV) -> Double? {
        switch x {
        case .null, .l: return nil
        case .n(let d): return d
        case .b(let b): return b ? 1.0 : 0.0
        case .s(let s): return KU.toDouble(KA.trim(s))
        }
    }
}
