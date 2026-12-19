import Foundation

// Portul Swift al OpsText.kt (1/3): ajutoare comune (OMap, OT), Names, Sections, Links.
// Pozițiile sunt deplasări în CARACTERE Swift; sortările sunt stabile (departajare cu indexul) și compară pe unități UTF-16, ca Kotlin.

/// Hartă cu ordinea inserării (ca `LinkedHashMap`): a doua scriere a aceleiași chei păstrează locul primei.
struct OMap {
    private(set) var keys: [String] = []
    private var d: [String: String] = [:]

    subscript(_ k: String) -> String? {
        get { d[k] }
        set {
            if let v = newValue {
                if d[k] == nil { keys.append(k) }
                d[k] = v
            } else if d[k] != nil {
                d[k] = nil
                keys.removeAll { $0 == k }
            }
        }
    }

    var count: Int { keys.count }
    var isEmpty: Bool { keys.isEmpty }
    var pairs: [(String, String)] { keys.map { ($0, d[$0] ?? "") } }
}

enum OT {
    /// O potrivire: început și sfârșit (în caractere) și grupurile (textul lor, „” când lipsesc).
    struct Hit { var a: Int; var b: Int; var g: [String] }

    /// `String.compareTo` din Kotlin: ordinea pe unități UTF-16.
    static func less(_ a: String, _ b: String) -> Bool { a.utf16.lexicographicallyPrecedes(b.utf16) }

    /// `sortedBy` stabil, după un șir-cheie.
    static func sortedBy<T>(_ a: [T], _ key: (T) -> String) -> [T] {
        let ks: [String] = a.map(key)
        let idx: [Int] = Array(a.indices).sorted { i, j in
            if less(ks[i], ks[j]) { return true }
            if less(ks[j], ks[i]) { return false }
            return i < j
        }
        return idx.map { a[$0] }
    }

    /// `sortedWith` stabil: `lt` e relația „strict mai mic”; la egalitate rămâne ordinea inițială.
    static func sorted<T>(_ a: [T], _ lt: (T, T) -> Bool) -> [T] {
        let idx: [Int] = Array(a.indices).sorted { i, j in
            if lt(a[i], a[j]) { return true }
            if lt(a[j], a[i]) { return false }
            return i < j
        }
        return idx.map { a[$0] }
    }

    /// `trim(c…)`, `trimStart`, `trimEnd` din Kotlin, pe scalari Unicode („\r\n” nu e un singur caracter aici).
    static func trimC(_ s: String, _ cs: String, start: Bool = true, end: Bool = true) -> String {
        let set = Set(cs.unicodeScalars)
        let u = Array(s.unicodeScalars)
        var a = 0
        var b = u.count
        if start { while a < b && set.contains(u[a]) { a += 1 } }
        if end { while b > a && set.contains(u[b - 1]) { b -= 1 } }
        var v = String.UnicodeScalarView()
        v.append(contentsOf: u[a..<b])
        return String(v)
    }

    /// `String.toIntOrNull()`: număr în intervalul Int32, altfel nil.
    static func int(_ s: String?) -> Int? {
        guard let t = s, let v = Int32(t) else { return nil }
        return Int(v)
    }

    /// `equals(x, ignoreCase = true)` din Kotlin.
    static func eqi(_ a: String, _ b: String) -> Bool { KU.lower(a) == KU.lower(b) }

    /// `subList(a, b)` fără excepții: limitele se strâng la listă.
    static func slice<T>(_ l: [T], _ a: Int, _ b: Int) -> [T] {
        let x = max(0, min(a, l.count))
        let y = max(x, min(b, l.count))
        return Array(l[x..<y])
    }

    /// `Double.toLong()` din Kotlin (saturează la limitele Long).
    static func toLong(_ d: Double) -> Int64 {
        if d.isNaN { return 0 }
        if d >= 9.223372036854775807e18 { return Int64.max }
        if d <= -9.223372036854775808e18 { return Int64.min }
        return Int64(d)
    }

    /// Potrivirile lui `rx` în `s`, cu pozițiile convertite din UTF-16 în caractere.
    static func hits(_ s: String, _ rx: RX) -> [Hit] {
        let ns = s as NSString
        let n16 = ns.length
        var map: [Int] = []
        let simple = n16 == s.count
        if !simple {
            var ci = 0
            for c in s {
                var k = String(c).utf16.count
                while k > 0 { map.append(ci); k -= 1 }
                ci += 1
            }
            map.append(ci)
        }
        func pos(_ i: Int) -> Int { simple ? i : map[min(i, map.count - 1)] }
        var out: [Hit] = []
        for r in rx.re.matches(in: s, range: NSRange(location: 0, length: n16)) {
            var g: [String] = []
            var i = 0
            while i < r.numberOfRanges {
                let rg = r.range(at: i)
                g.append(rg.location == NSNotFound ? "" : ns.substring(with: rg))
                i += 1
            }
            out.append(Hit(a: pos(r.range.location), b: pos(r.range.location + r.range.length), g: g))
        }
        return out
    }
}

/// Nume de fișiere și căi pentru note noi.
enum Names {
    private static let bad = RX(#"[\\/:*?"<>|#^\[\]]"#)
    private static let ws = RX(KU.WS + "+")

    /// Titlu → nume de fișier, fără caracterele care sunt interzise sau strică legăturile.
    static func file(_ title: String) -> String {
        let a = ws.replace(bad.replace(title) { _ in " " }) { _ in " " }
        let b = OT.trimC(a.trimmed, ".").trimmed
        return String((b.isEmpty ? "Untitled" : b).prefix(120)).trimmed
    }

    static func path(_ folder: String, _ name: String) -> String {
        (KU.isBlank(folder) ? "" : OT.trimC(folder.trimmed, "/") + "/") + name + ".md"
    }

    /// O cale liberă: adaugă „ 2”, „ 3” … dacă există deja (fără deosebire de litere) sau e în `taken`.
    static func free(_ v: Vault, _ folder: String, _ name: String, _ taken: [String] = []) -> String {
        var used = Set<String>()
        for p in v.paths + taken { used.insert(KU.lower(p)) }
        var p = path(folder, name)
        var i = 2
        while used.contains(KU.lower(p)) { p = path(folder, name + " " + String(i)); i += 1 }
        return p
    }

    static func folder(_ path: String) -> String { path.beforeLast("/", "") }
}

/// Secțiuni: un titlu și tot ce urmează până la următorul titlu de același nivel sau mai sus.
enum Sections {
    private static let headRe = RX("^(#{1,6})(" + KU.WS + "+.*)$")

    /// (prima linie, linia de după ultima) pentru titlul cu indexul `i` din `Md.parse(text).headings`.
    static func range(_ text: String, _ i: Int) -> (Int, Int)? {
        let hs = Md.parse(text).headings
        if i < 0 || i >= hs.count { return nil }
        let all = text.lines
        var end = (all.count > 1 && all[all.count - 1].isEmpty) ? all.count - 1 : all.count
        var j = i + 1
        while j < hs.count {
            if hs[j].level <= hs[i].level { end = hs[j].line; break }
            j += 1
        }
        return (hs[i].line, end)
    }

    /// Indexul titlului care cuprinde linia `line` (cel mai apropiat de deasupra), sau nil.
    static func at(_ text: String, _ line: Int) -> Int? {
        var r: Int? = nil
        for (i, h) in Md.parse(text).headings.enumerated() {
            if h.line <= line { r = i } else { break }
        }
        return r
    }

    /// Numărul liniei (de la 0) la poziția `offset`, în caractere.
    static func lineOf(_ text: String, _ offset: Int) -> Int {
        let ch = Array(text)
        let n = min(max(offset, 0), ch.count)
        var c = 0
        for x in ch[0..<n] { for u in x.unicodeScalars where u == "\n" { c += 1 } }
        return c
    }

    private static func isFence(_ l: String) -> Bool {
        let t = KU.trimStartWS(l)
        return t.hasPrefix("```") || t.hasPrefix("~~~")
    }

    /// Primul titlu devine de nivel 1, celelalte coboară la fel (minim 1); blocurile de cod rămân neatinse.
    static func promote(_ lines: [String]) -> [String] {
        var fence = false
        var first = 0
        for l in lines {
            if isFence(l) { fence.toggle(); continue }
            if !fence, let m = headRe.full(l) { first = m[1].count; break }
        }
        if first <= 1 { return lines }
        let d = first - 1
        fence = false
        var out: [String] = []
        for l in lines {
            if isFence(l) { fence.toggle(); out.append(l); continue }
            if !fence, let m = headRe.full(l) { out.append(KU.rep("#", max(m[1].count - d, 1)) + m[2]) } else { out.append(l) }
        }
        return out
    }

    /// Ce rămâne în locul textului mutat: legătură, încorporare sau nimic.
    static func leave(_ mode: String, _ name: String) -> String {
        switch mode {
        case "embed": return "![[" + name + "]]"
        case "none": return ""
        default: return "[[" + name + "]]"
        }
    }
}

/// Legături: înlocuirea lor cu text simplu și redenumirea titlurilor în `[[Notă#Titlu]]`.
enum Links {
    private static let wiki = RX(#"(!?)\[\[([^\[\]|#^\n]*)([^\[\]\n]*\]\])"#)
    private static let headingRe = RX(#"(!?\[\[)([^\[\]|#^\n]*)#([^\[\]|^\n#]*)((?:\|[^\[\]\n]*)?\]\])"#)

    /// Înlocuiește legăturile către `targets` cu textul lor (aliasul sau ținta); încorporările spre ele dispar.
    static func strip(_ text: String, _ targets: Set<String>, dropEmbeds: Bool = true) -> String {
        var low = Set<String>()
        for t in targets { low.insert(KU.lower(t)) }
        return wiki.replace(text) { g in
            let tgt = g[2].trimmed.removingSuffix(".md")
            if !low.contains(KU.lower(tgt)) { return g[0] }
            if g[1] == "!" { return dropEmbeds ? "" : g[0] }
            let tail = g[3].removingSuffix("]]")
            let alias = tail.contains("|") ? tail.after("|").trimmed : ""
            return alias.isEmpty ? tgt : alias
        }
    }

    /// Redenumește titlul `old` în `new` în legăturile `[[Notă#Titlu]]` care duc la `path`; `from` = nota care conține textul (pentru `[[#Titlu]]`).
    static func renameHeading(_ v: Vault, _ text: String, _ from: String, _ path: String, _ old: String, _ new: String) -> String {
        headingRe.replace(text) { g in
            let tgt = g[2].trimmed
            let to: String? = tgt.isEmpty ? from : v.resolve(tgt, from: from)
            if to == path && OT.eqi(g[3].trimmed, old) { return g[1] + g[2] + "#" + new + g[4] }
            return g[0]
        }
    }
}
