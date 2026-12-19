import Foundation

// Ajutoare pentru portul formulelor: ce fac în Kotlin/Java șirurile (unități UTF-16), `String.format("%.nf")`
// și înlocuirile cu regex (`$1`, `\`) — Swift sau ICU se poartă altfel.

extension Formula {
    /// `lowercase().trimEnd('s')`: numele unei unități de timp („days” → „day”).
    static func unit(_ s: String) -> String { OT.trimC(KU.lower(s), "s", start: false) }

    /// `coerceIn(lo, hi)` pe întregi.
    static func clamp(_ x: Int, _ lo: Int, _ hi: Int) -> Int { min(max(x, lo), hi) }

    /// `String.indexOf(needle)` pe unități UTF-16 (-1 dacă lipsește).
    static func indexOf16(_ s: String, _ needle: String) -> Int {
        let a = Array(s.utf16), b = Array(needle.utf16)
        if b.isEmpty { return 0 }
        var i = 0
        while i + b.count <= a.count {
            if a[i..<(i + b.count)].elementsEqual(b) { return i }
            i += 1
        }
        return -1
    }

    /// `String.split(sep)` din Kotlin (sep nevid): păstrează și șirurile goale de la sfârșit.
    static func ksplit(_ s: String, _ sep: String) -> [String] {
        let a = Array(s.utf16), b = Array(sep.utf16)
        var out: [String] = []
        var start = 0, i = 0
        while i + b.count <= a.count {
            if a[i..<(i + b.count)].elementsEqual(b) {
                out.append(String(decoding: a[start..<i], as: UTF16.self))
                i += b.count
                start = i
            } else { i += 1 }
        }
        out.append(String(decoding: a[start...], as: UTF16.self))
        return out
    }

    static func startsIC(_ s: String, _ p: String) -> Bool { TaskKit.eqIC(TaskKit.take(s, TaskKit.len(p)), p) }

    static func endsIC(_ s: String, _ p: String) -> Bool {
        let ls = TaskKit.len(s), lp = TaskKit.len(p)
        return ls >= lp && TaskKit.eqIC(TaskKit.sub(s, ls - lp), p)
    }

    /// `String.reversed()` din Kotlin (StringBuilder.reverse: perechile surogat rămân întregi).
    static func reverseStr(_ s: String) -> String { String(String.UnicodeScalarView(s.unicodeScalars.reversed())) }

    /// Prima unitate UTF-16 cu majusculă, restul neschimbat (`substring(0, 1).uppercase() + substring(1)`).
    static func capitalize(_ s: String) -> String {
        let u = Array(s.utf16)
        if u.isEmpty { return s }
        if UTF16.isLeadSurrogate(u[0]) || UTF16.isTrailSurrogate(u[0]) { return s }
        return String(decoding: [u[0]], as: UTF16.self).uppercased() + String(decoding: u[1...], as: UTF16.self)
    }

    /// `Math.min` din Java: NaN se propagă, iar -0.0 e mai mic decât 0.0.
    static func jmin(_ a: Double, _ b: Double) -> Double {
        if a.isNaN { return a }
        if a == 0 && b == 0 && b.sign == .minus { return b }
        return a <= b ? a : b
    }

    /// `Math.max` din Java: NaN se propagă, iar -0.0 e mai mic decât 0.0.
    static func jmax(_ a: Double, _ b: Double) -> Double {
        if a.isNaN { return a }
        if a == 0 && b == 0 && a.sign == .minus { return b }
        return a >= b ? a : b
    }

    static func kmin(_ l: [Double]) -> Double { l.dropFirst().reduce(l[0]) { jmin($0, $1) } }

    static func kmax(_ l: [Double]) -> Double { l.dropFirst().reduce(l[0]) { jmax($0, $1) } }

    /// `String.format(Locale.ROOT, "%.<d>f", r)` din Java: cifrele cele mai scurte ale lui |r| (ca Double.toString), rotunjite „jumătate în sus”.
    static func javaFixed(_ r: Double, _ d: Int) -> String {
        if r.isNaN { return "NaN" }
        if r.isInfinite { return r < 0 ? "-Infinity" : "Infinity" }
        let s = KA.dstr(abs(r))
        var mant = s
        var exp = 0
        if let k = s.firstIndex(of: "E") {
            mant = String(s[..<k])
            exp = Int(s[s.index(after: k)...]) ?? 0
        }
        let parts = mant.components(separatedBy: ".")
        let ip = parts[0], fp = parts.count > 1 ? parts[1] : ""
        let digits = Array(ip + fp)
        let point = ip.count + exp
        var intD: [Character], fracD: [Character]
        if point <= 0 { intD = ["0"]; fracD = Array(repeating: "0", count: -point) + digits }
        else if point >= digits.count { intD = digits + Array(repeating: "0", count: point - digits.count); fracD = [] }
        else { intD = Array(digits[..<point]); fracD = Array(digits[point...]) }
        var all = intD + Array(fracD.prefix(d))
        let roundUp = fracD.count > d && (fracD[d].wholeNumberValue ?? 0) >= 5
        if fracD.count < d { all += Array(repeating: "0", count: d - fracD.count) }
        var ilen = intD.count
        if roundUp {
            var k = all.count - 1
            while k >= 0 {
                if all[k] == "9" { all[k] = "0"; k -= 1 } else { all[k] = Character(String((all[k].wholeNumberValue ?? 0) + 1)); break }
            }
            if k < 0 { all.insert("1", at: 0); ilen += 1 }
        }
        let ipart = String(all[..<ilen]), fpart = String(all[ilen...])
        return (r.sign == .minus ? "-" : "") + ipart + (d > 0 ? "." + fpart : "")
    }

    /// Grupele numite `(?<nume>…)` ale unui regex Java, cu indicele grupei (grupele se numără după paranteza deschisă).
    static func groupNames(_ p: String) -> [String: Int] {
        let u = Array(p.utf16)
        var names: [String: Int] = [:]
        var n = 0
        var i = 0
        var depth = 0
        while i < u.count {
            let c = u[i]
            if c == 92 { i += 2; continue }
            if depth > 0 {
                if c == 91 { depth += 1 } else if c == 93 { depth -= 1 }
            } else if c == 91 {
                depth = 1
            } else if c == 40 {
                if i + 1 < u.count && u[i + 1] == 63 {
                    if i + 3 < u.count && u[i + 2] == 60 && u[i + 3] != 61 && u[i + 3] != 33 {
                        n += 1
                        var j = i + 3
                        var name: [UInt16] = []
                        while j < u.count && u[j] != 62 { name.append(u[j]); j += 1 }
                        names[String(decoding: name, as: UTF16.self)] = n
                    }
                } else {
                    n += 1
                }
            }
            i += 1
        }
        return names
    }

    /// `Regex.replace(input, replacement)` din Kotlin: `$n` = grupa n, `${nume}` = grupa numită, `\x` = x literal; nil pentru o înlocuire
    /// greșită (Java ar arunca excepție). Fără potriviri, textul rămâne neschimbat.
    static func javaReplaceAll(_ rx: TaskKit.Rx, _ s: String, _ repl: String, _ names: [String: Int] = [:]) -> String? {
        let ms = rx.findAll(s)
        if ms.isEmpty { return s }
        let ns = s as NSString
        let r = Array(repl.utf16)
        var out = ""
        var last = 0
        for m in ms {
            out += ns.substring(with: NSRange(location: last, length: m.start - last))
            guard let x = expand(r, m.g, names) else { return nil }
            out += x
            last = m.end
        }
        return out + ns.substring(from: last)
    }

    private static func expand(_ r: [UInt16], _ g: [String], _ names: [String: Int]) -> String? {
        var res: [UInt16] = []
        var c = 0
        let groups = g.count - 1
        while c < r.count {
            let ch = r[c]
            if ch == 92 {
                c += 1
                if c == r.count { return nil }
                res.append(r[c])
                c += 1
            } else if ch == 36 {
                c += 1
                if c == r.count { return nil }
                if r[c] == 123 {
                    c += 1
                    let st = c
                    while c < r.count, (r[c] >= 48 && r[c] <= 57) || (r[c] >= 65 && r[c] <= 90) || (r[c] >= 97 && r[c] <= 122) { c += 1 }
                    if c == st || c == r.count || r[c] != 125 || r[st] <= 57 { return nil }
                    guard let gi = names[String(decoding: Array(r[st..<c]), as: UTF16.self)], gi < g.count else { return nil }
                    res.append(contentsOf: g[gi].utf16)
                    c += 1
                    continue
                }
                var ref = Int(r[c]) - 48
                if ref < 0 || ref > 9 { return nil }
                c += 1
                while c < r.count {
                    let nd = Int(r[c]) - 48
                    if nd < 0 || nd > 9 || groups < ref * 10 + nd { break }
                    ref = ref * 10 + nd
                    c += 1
                }
                if ref > groups { return nil }
                res.append(contentsOf: g[ref].utf16)
            } else {
                res.append(ch)
                c += 1
            }
        }
        return String(decoding: res, as: UTF16.self)
    }
}
