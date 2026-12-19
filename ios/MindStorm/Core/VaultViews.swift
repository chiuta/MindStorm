import Foundation

// Portul Swift al Views.kt (1/4): coloane, alegerea notelor, sortare, grupare. Vederile propriu-zise sunt în VaultViews2/3/4.swift.
// Alegerile vederii sunt un dicționar de text (aceleași chei ca parametrii comenzilor și ca o vedere salvată).
// Excepțiile Kotlin (FormulaError) sunt `throws`; hărțile cu ordinea inserării sunt `OGroups`.

/// O coloană de vedere: un câmp (`name`) sau o formulă (`node`), cu eticheta ei. E clasă: coloanele se compară prin identitate.
final class VCol {
    let label: String
    let name: String?
    let node: FNode?

    init(_ label: String, _ name: String?, _ node: FNode?) {
        self.label = label
        self.name = name
        self.node = node
    }
}

/// Hartă cu ordinea inserării pentru grupări (`LinkedHashMap<String, MutableList<T>>`); cheile se compară exact, pe unități UTF-16.
struct OGroups<T> {
    private(set) var keys: [String] = []
    private var lists: [[T]] = []
    private var idx: [TaskKit.K16: Int] = [:]

    mutating func add(_ k: String, _ item: T) {
        let id = TaskKit.K16(k)
        if let i = idx[id] { lists[i].append(item) } else { idx[id] = keys.count; keys.append(k); lists.append([item]) }
    }

    func get(_ k: String) -> [T] { idx[TaskKit.K16(k)].map { lists[$0] } ?? [] }
}

struct SortKey {
    let col: VCol
    let desc: Bool
}

enum Views {
    static let types = ["table", "list", "board", "calendar", "gallery", "timeline", "chart", "pivot", "query"]
    static let opChoices = ["count", "sum", "avg", "min", "max", "median", "unique", "filled"]
    static let numericOps: Set<String> = ["sum", "avg", "min", "max", "median", "range"]
    static let dateOps: Set<String> = ["earliest", "latest"]
    private static let labelEq = TaskKit.Rx("([^=<>!(){}\\[\\]\"']+?)" + TaskKit.S + "*=(?!=)" + TaskKit.S + "*(" + TaskKit.DOT + "+)")

    // ------------------------------------------------------------------ texte

    /// Text de la utilizator pus într-un raport: un „@” la început nu trebuie luat drept cheie de traducere.
    static func raw(_ s: String) -> String { TaskKit.starts(s, "@") ? "\u{200B}" + s : s }

    /// Argument într-un text `@cheie|arg`: fără „|”, fără „@” la început.
    static func arg(_ s: String) -> String { raw(KU.lit(KU.lit(s, "|", "¦"), "\n", " ")) }

    /// Codează o hartă într-un text (cheile în ordine alfabetică, ca rezultatul să fie stabil).
    static func enc(_ m: [String: String]) -> String {
        m.keys.sorted { KA.cmp($0, $1) < 0 }.map { $0 + "\u{1f}" + (m[$0] ?? "") }.joined(separator: "\u{1e}")
    }

    static func dec(_ s: String) -> [String: String] {
        var m: [String: String] = [:]
        if s.isEmpty { return m }
        for p in s.components(separatedBy: "\u{1e}") {
            if let i = p.firstIndex(of: "\u{1f}"), i != p.startIndex { m[String(p[..<i])] = String(p[p.index(after: i)...]) }
        }
        return m
    }

    static func a(_ m: [String: String], _ k: String) -> String { KA.trim(m[k] ?? "") }
    static func n(_ m: [String: String], _ k: String, _ d: Int) -> Int { TaskKit.toIntOrNull(a(m, k)) ?? d }

    // ------------------------------------------------------------------ coloane

    static func splitTop(_ s: String) -> [String] {
        var out: [String] = []
        var cur = String.UnicodeScalarView()
        var depth = 0
        var q: Unicode.Scalar = " "
        for c in s.unicodeScalars {
            if q != " " { cur.append(c); if c == q { q = " " } }
            else if c == "\"" || c == "'" { q = c; cur.append(c) }
            else if c == "(" || c == "[" || c == "{" { depth += 1; cur.append(c) }
            else if c == ")" || c == "]" || c == "}" { depth -= 1; cur.append(c) }
            else if c == "," && depth <= 0 { out.append(KA.trim(String(cur))); cur = String.UnicodeScalarView() }
            else { cur.append(c) }
        }
        out.append(KA.trim(String(cur)))
        return out.filter { !$0.isEmpty }
    }

    static func parseCol(_ item: String) throws -> VCol {
        let t = KA.trim(item)
        if TaskKit.starts(t, "=") {
            let e = KA.trim(TaskKit.sub(t, 1))
            return VCol(e, nil, try Formula.parse(e))
        }
        if let m = labelEq.entire(t) { return VCol(KA.trim(m[1]), nil, try Formula.parse(KA.trim(m[2]))) }
        return VCol(t, t, nil)
    }

    static func cols(_ m: [String: String]) throws -> [VCol] { try splitTop(a(m, "cols")).map { try parseCol($0) } }

    /// Valoarea unei coloane pentru o notă; o eroare de evaluare dă „#ERR”.
    static func cell(_ c: VCol, _ p: String, _ env: Env) -> FV {
        env.path = p
        do {
            if let n = c.node { return try Formula.eval(n, env) }
            return env.get(p, c.name ?? "")
        } catch { return .s("#ERR") }
    }

    static func isName(_ c: VCol) -> Bool { c.name.map { KU.lower($0) == "file.name" } ?? false }

    /// Coloanele afișate: numele notei mereu prima (dacă nu e cerută explicit), apoi cele alese.
    static func shown(_ cols: [VCol]) -> [VCol] { cols.contains { isName($0) } ? cols : [VCol("@t_col_note", "file.name", nil)] + cols }

    // ------------------------------------------------------------------ alegerea notelor

    static func sortKeys(_ s: String, _ cols: [VCol]) throws -> [SortKey] {
        try splitTop(s).map { raw0 in
            var t = KA.trim(raw0)
            var desc = false
            if TaskKit.starts(t, "-") { desc = true; t = KA.trim(TaskKit.sub(t, 1)) }
            let low = KU.lower(t)
            if TaskKit.ends(low, " desc") { desc = true; t = KA.trim(TaskKit.sub(t, 0, TaskKit.len(t) - 5)) }
            else if TaskKit.ends(low, " asc") { t = KA.trim(TaskKit.sub(t, 0, TaskKit.len(t) - 4)) }
            let known = cols.first { TaskKit.eqIC($0.label, t) }
            return SortKey(col: try known ?? parseCol(t), desc: desc)
        }
    }

    static func cmpKey(_ x: FV, _ y: FV, _ desc: Bool) -> Int {
        func blank(_ v: FV) -> Bool { if case .null = v { return true }; if case .s(let s) = v { return s.isEmpty }; return false }
        let ex = blank(x), ey = blank(y)
        if ex && ey { return 0 }
        if ex { return 1 }
        if ey { return -1 }
        let d = Formula.compare(x, y)
        return desc ? -d : d
    }

    /// Notele vederii: domeniul, filtrul (formulă), ordinea și limita.
    static func select(_ v: Vault, _ m: [String: String], _ env: Env, _ cols: [VCol]) throws -> [String] {
        var paths = VQuery.scope(v, a(m, "scope"))
        let f = a(m, "filter")
        if !f.isEmpty {
            let node = try Formula.parse(f)
            paths = paths.filter { p in
                env.path = p
                if let r = try? Formula.eval(node, env) { return Formula.truthy(r) }
                return false
            }
        }
        let keys = try sortKeys(a(m, "sort"), cols)
        if !keys.isEmpty {
            var vals: [TaskKit.K16: [FV]] = [:]
            for p in paths { vals[TaskKit.K16(p)] = keys.map { cell($0.col, p, env) } }
            paths = KA.sorted(paths) { p, q in
                let vp = vals[TaskKit.K16(p)] ?? [], vq = vals[TaskKit.K16(q)] ?? []
                for (i, k) in keys.enumerated() {
                    let d = cmpKey(vp[i], vq[i], k.desc)
                    if d != 0 { return d }
                }
                return 0
            }
        }
        let lim = n(m, "limit", 0)
        return lim > 0 ? Array(paths.prefix(lim)) : paths
    }

    /// Cheile de grupare ale unei valori: o listă pune nota în fiecare grup; golul e grupul „”.
    static func groupKeys(_ x: FV) -> [String] {
        if case .l(let l) = x {
            let ks = Fields.distinct(l.map { Fields.show($0) }.filter { !$0.isEmpty })
            return ks.isEmpty ? [""] : ks
        }
        return [Fields.show(x)]
    }

    /// Grupele ordonate: întâi cele din `order`, apoi restul crescător; grupul gol la sfârșit.
    static func groups(_ paths: [String], _ col: VCol, _ env: Env, _ order: String) -> [(String, [String])] {
        var map = OGroups<String>()
        for p in paths { for k in groupKeys(cell(col, p, env)) { map.add(k, p) } }
        let pref = splitTop(order).map { KA.trim($0) }
        var first: [String] = []
        for o in pref {
            if let k = map.keys.first(where: { kk in TaskKit.eqIC(kk, o) && !first.contains(where: { TaskKit.eq($0, kk) }) }) { first.append(k) }
        }
        let rest = KA.sorted(map.keys.filter { k in !first.contains(where: { TaskKit.eq($0, k) }) }) { cmpKey(.s($0), .s($1), false) }
        return (first + rest).map { ($0, map.get($0)) }
    }

    static func head(_ k: String, _ count: Int) -> String { "@t_group_head|" + (k.isEmpty ? "@t_none" : arg(k)) + "|" + String(count) }

    static func parts(_ c: [VCol], _ p: String, _ env: Env, _ skip: VCol? = nil) -> String {
        var l: [String] = []
        for x in c {
            if x === skip || isName(x) { continue }
            let s = Fields.show(cell(x, p, env))
            if !s.isEmpty { l.append(x.name != nil ? s : x.label + ": " + s) }
        }
        return l.joined(separator: " · ")
    }

    static func none(_ title: String) -> VReport { VReport(title: title, blocks: [.l([RItem(text: "@m_no_notes")])]) }
}
