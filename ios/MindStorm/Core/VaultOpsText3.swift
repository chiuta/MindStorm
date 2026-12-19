import Foundation

// Portul Swift al OpsText.kt (3/3): AutoLink — legarea automată a numelor de note care apar în text.

enum AutoLink {
    private static let skip = RX(#"!?\[\[[^\]\n]*\]\]|!?\[[^\]\n]*\]\([^)\n]*\)|https?://"# + KU.NWS + #"+|<[^>\n]+>|\[[^\]\n]*\]"#)
    private static let headRe = RX("^#{1,6}" + KU.WS)

    /// Ținta unei legături spre notă: numele scurt dacă e unic, altfel calea fără .md.
    static func target(_ v: Vault, _ p: String) -> String {
        let n = Md.baseName(p)
        return v.paths.filter { Md.baseName($0) == n }.count == 1 ? n : p.removingSuffix(".md")
    }

    /// Nume care pot fi legate (titlu și aliasuri, cel puțin 3 litere) -> ținta legăturii.
    static func names(_ v: Vault, _ paths: [String]) -> [(String, String)] {
        var counts: [String: Int] = [:]
        for p in v.paths { counts[Md.baseName(p), default: 0] += 1 }
        var out: [(String, String)] = []
        for p in paths {
            let n = Md.baseName(p)
            let t = counts[n] == 1 ? n : p.removingSuffix(".md")
            if n.utf16.count >= 3 { out.append((n, t)) }
            for a in v.aliases(p) where a.utf16.count >= 3 { out.append((a, t)) }
        }
        return out
    }

    /// Numele (cu litere mici) rămase de legat, în ordinea în care intră în expresie, și ținta fiecăruia.
    private static func keep(_ text: String, _ names: [(String, String)], _ skipNames: Set<String>) -> [(String, String)] {
        let low = KU.lower(text)
        var byLow: [String: String] = [:]
        var ambiguous = Set<String>()
        for (n, t) in names {
            let k = KU.lower(n)
            if let o = byLow[k] { if o != t { ambiguous.insert(k) } } else { byLow[k] = t }
        }
        let order = OT.sorted(names) { a, b in
            let x = a.0.utf16.count, y = b.0.utf16.count
            return x != y ? x > y : OT.less(KU.lower(a.0), KU.lower(b.0))
        }
        var out: [(String, String)] = []
        var seen = Set<String>()
        for (n, _) in order {
            let k = KU.lower(n)
            if skipNames.contains(k) || ambiguous.contains(k) || low.range(of: k, options: .literal) == nil { continue }
            if seen.insert(k).inserted, let t = byLow[k] { out.append((k, t)) }
        }
        return out
    }

    /// Transformă în legături `[[Notă]]` numele din `names` care apar ca text simplu (nu în cod, titluri, legături sau adrese).
    /// `first`: doar prima apariție a fiecărui nume. `skipNames`: nume (cu litere mici) care nu se leagă (nota însăși).
    static func link(_ text: String, _ names: [(String, String)], _ first: Bool, skipNames: Set<String> = [], skipFront: Bool = true) -> String {
        let kept = keep(text, names, skipNames)
        if kept.isEmpty { return text }
        var tgt: [String: String] = [:]
        for (k, t) in kept { tgt[k] = t }
        let alt = kept.map { NSRegularExpression.escapedPattern(for: $0.0) }.joined(separator: "|")
        let re = RX(#"(?<![\p{L}\p{N}_#/@])("# + alt + #")(?![\p{L}\p{N}_])"#, [.caseInsensitive])
        let start = skipFront ? Md.frontmatter(text).1 : 0
        let lines = text.lines
        let masked = Md.mask(text).lines
        var used = Set<String>()
        var out: [String] = []
        out.reserveCapacity(lines.count)
        for (n, line) in lines.enumerated() {
            let m: String = n < masked.count ? masked[n] : line
            if n < start || KU.isBlank(m) || headRe.test(m) { out.append(line); continue }
            let work = skip.replace(m) { g in String(repeating: " ", count: g[0].count) }
            if work.count != line.count { out.append(line); continue }
            var hs: [OT.Hit] = []
            for h in OT.hits(work, re) {
                let key = KU.lower(h.g[1])
                if first && used.contains(key) { continue }
                used.insert(key)
                hs.append(h)
            }
            var s = Array(line)
            for h in hs.reversed() {
                guard let t = tgt[KU.lower(h.g[1])] else { continue }
                let shown = KU.sub(s, h.a, h.b)
                let repl = shown == t ? "[[" + t + "]]" : "[[" + t + "|" + shown + "]]"
                s = Array(KU.sub(s, 0, h.a) + repl + KU.sub(s, h.b, s.count))
            }
            out.append(String(s))
        }
        return out.joined(separator: "\n")
    }
}
