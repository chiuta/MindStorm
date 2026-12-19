import Foundation

// Portul Swift al obiectului FindReplace din CmdExtra.kt: căutare și înlocuire în text, literal sau cu expresie regulată.
// Tiparul utilizatorului e în sintaxa Java (tradus în ICU prin TaskKit.icu). Limita de 2 secunde a clasei Timed din Kotlin se obține cu
// NSRegularExpression.enumerateMatches și .reportProgress. Șablonul de înlocuire urmează regulile lui Java (Matcher.appendReplacement):
// `$1`, `${nume}`, `\x`; o referință de grup inexistentă sau un șablon prost format dă Bad, la fel ca în Kotlin.

/// Căutare și înlocuire în text: literal sau expresie regulată, cu o limită de timp pentru tipare scrise prost.
enum FindReplace {
    struct Bad: Error {}

    /// Limita lui `Timed` din Kotlin: 2 secunde.
    private static let limitNs: UInt64 = 2_000_000_000

    /// `(?s)` din Java (și `(?is)`, `(?s:…)`): TaskKit.icu înlocuiește „.” cu o clasă fără terminatori de linie, ceea ce ar anula flagul;
    /// în acest caz „.” rămâne pe seama lui ICU, care înțelege `(?s)` direct.
    private static let dotAll = RX(#"\(\?[idmsuxU]*s[idmsuxU]*(?:-[idmsuxU]*)?[:)]"#)

    /// Tiparul gata de folosit: literal (escapat) sau regex; gol sau prost scris dă Bad. „case=no” = `.caseInsensitive`.
    static func regex(_ find: String, _ regex: Bool, _ matchCase: Bool) throws -> NSRegularExpression {
        if find.isEmpty { throw Bad() }
        var p: String
        if regex {
            p = TaskKit.icu(find)
            if dotAll.test(find) { p = KU.lit(p, TaskKit.DOT, ".") }
        } else {
            p = NSRegularExpression.escapedPattern(for: find)
        }
        do { return try NSRegularExpression(pattern: p, options: matchCase ? [] : [.caseInsensitive]) } catch { throw Bad() }
    }

    /// Potrivirile lui `rx` în `text` (doar prima dacă `first`); depășirea limitei de timp aruncă Bad.
    private static func scan(_ text: String, _ rx: NSRegularExpression, _ first: Bool) throws -> [NSTextCheckingResult] {
        let t0 = DispatchTime.now().uptimeNanoseconds
        var out: [NSTextCheckingResult] = []
        var late = false
        let range = NSRange(location: 0, length: (text as NSString).length)
        rx.enumerateMatches(in: text, options: [.reportProgress], range: range) { (m: NSTextCheckingResult?, flags: NSRegularExpression.MatchingFlags, stop: UnsafeMutablePointer<ObjCBool>) in
            if flags.contains(.progress) {
                if DispatchTime.now().uptimeNanoseconds &- t0 > limitNs { late = true; stop.pointee = true }
                return
            }
            if let m = m {
                out.append(m)
                if first { stop.pointee = true }
            }
        }
        if late { throw Bad() }
        return out
    }

    private enum Seg { case lit(String), group(Int), named(String) }

    private static let namedGroup = RX(#"\(\?<([A-Za-z][A-Za-z0-9]*)>"#)

    private static func isAlnum(_ u: UInt16) -> Bool { (u >= 48 && u <= 57) || (u >= 65 && u <= 90) || (u >= 97 && u <= 122) }

    /// Șablonul de înlocuire ca în Java: `\x` pune x întocmai; `$n` ia cifrele cât timp grupul există; `${nume}` cere un grup cu nume.
    /// NSRegularExpression nu aruncă singur la `$9` fără grup 9: aici se verifică față de numărul de grupuri al tiparului.
    private static func parse(_ t: String, _ rx: NSRegularExpression) throws -> [Seg] {
        let u = Array(t.utf16)
        let groups = rx.numberOfCaptureGroups
        var segs: [Seg] = []
        var lit: [UInt16] = []
        func flush() {
            if !lit.isEmpty { segs.append(.lit(String(decoding: lit, as: UTF16.self))); lit = [] }
        }
        var i = 0
        while i < u.count {
            let ch = u[i]
            if ch == 92 {
                i += 1
                if i >= u.count { throw Bad() }
                lit.append(u[i])
                i += 1
            } else if ch == 36 {
                i += 1
                if i >= u.count { throw Bad() }
                if u[i] == 123 {
                    i += 1
                    var name: [UInt16] = []
                    while i < u.count && isAlnum(u[i]) { name.append(u[i]); i += 1 }
                    if name.isEmpty || i >= u.count || u[i] != 125 || (name[0] >= 48 && name[0] <= 57) { throw Bad() }
                    let nm = String(decoding: name, as: UTF16.self)
                    if !namedGroup.all(rx.pattern).contains(where: { $0[1] == nm }) { throw Bad() }
                    i += 1
                    flush()
                    segs.append(.named(nm))
                    continue
                }
                if u[i] < 48 || u[i] > 57 { throw Bad() }
                var ref = Int(u[i]) - 48
                if ref > groups { throw Bad() }
                i += 1
                while i < u.count && u[i] >= 48 && u[i] <= 57 {
                    let next = ref * 10 + Int(u[i]) - 48
                    if next > groups { break }
                    ref = next
                    i += 1
                }
                flush()
                segs.append(.group(ref))
            } else {
                lit.append(ch)
                i += 1
            }
        }
        flush()
        return segs
    }

    private static func expand(_ segs: [Seg], _ m: NSTextCheckingResult, _ ns: NSString) -> String {
        var out = ""
        for s in segs {
            switch s {
            case .lit(let t): out += t
            case .group(let g):
                let r = m.range(at: g)
                if r.location != NSNotFound { out += ns.substring(with: r) }
            case .named(let n):
                let r = m.range(withName: n)
                if r.location != NSNotFound { out += ns.substring(with: r) }
            }
        }
        return out
    }

    /// (text nou, număr de înlocuiri). În modul literal, `with` se pune întocmai; în modul regex, `$1` și `${nume}` se înțeleg.
    static func apply(_ text: String, _ rx: NSRegularExpression, _ with: String, _ literal: Bool) throws -> (String, Int) {
        let ms = try scan(text, rx, false)
        if ms.isEmpty { return (text, 0) }
        let segs: [Seg] = literal ? [.lit(with)] : try parse(with, rx)
        let ns = text as NSString
        var out = ""
        var last = 0
        for m in ms {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            out += expand(segs, m, ns)
            last = m.range.location + m.range.length
        }
        out += ns.substring(from: last)
        return (out, ms.count)
    }

    /// Linia în care e prima potrivire, scurtată.
    static func excerpt(_ text: String, _ rx: NSRegularExpression) -> String {
        guard let m = (try? scan(text, rx, true))?.first else { return "" }
        let u = Array(text.utf16)
        let at = m.range.location
        var a = 0
        var k = min(at - 1, u.count - 1)
        while k >= 0 { if u[k] == 10 { a = k + 1; break }; k -= 1 }
        var b = u.count
        k = max(at, 0)
        while k < u.count { if u[k] == 10 { b = k; break }; k += 1 }
        let s = KA.trim(String(decoding: u[a..<b], as: UTF16.self))
        return s.utf16.count > 90 ? KA.takeStr(s, 89) + "…" : s
    }
}
