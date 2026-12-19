import Foundation

// Portul Swift al Tasks.kt: sarcini (TaskX, TaskParse, TaskEdit, Rule/Recur, TQuery/TaskQuery, TaskView, DayPlan).
// Regexurile sunt scrise cu clasele Java (\s, \d, \w ASCII, „.” fără terminatorii de linie Java) și rulate prin TaskKit.Rx,
// care reproduce matchEntire/find/findAll/replace din Kotlin. Șirurile se compară, se taie și se măsoară pe unități UTF-16, ca în Kotlin;
// pozițiile din text (Out.edit) rămân în caractere, ca în VaultCmdEdit.

/// Unelte comune ale modulelor de sarcini și de note periodice.
enum TaskKit {
    // Clasele Java în sintaxă ICU (ICU are \s, \d, \w Unicode, iar „.” exclude și \u000B, \u000C).
    static let S = KU.WS
    static let NS = KU.NWS
    static let D = "[0-9]"
    static let W = "[A-Za-z0-9_]"
    static let DOT = #"[^\n\r\u0085\u2028\u2029]"#

    /// O potrivire: `g[0]` = tot, `g[i]` = grupa i („” dacă n-a participat), poziții în unități UTF-16.
    struct Hit {
        let g: [String]
        let start: Int
        let end: Int
        var value: String { g[0] }
    }

    /// Regex cu semantica java.util.regex / Kotlin `Regex`, peste NSRegularExpression.
    struct Rx {
        private let re: NSRegularExpression
        private let whole: NSRegularExpression

        init(_ p: String, ci: Bool = false) {
            let o: NSRegularExpression.Options = ci ? [.caseInsensitive] : []
            re = try! NSRegularExpression(pattern: p, options: o)
            whole = try! NSRegularExpression(pattern: #"\A(?:"# + p + #")\z"#, options: o)
        }

        /// Regex dat de utilizator, în sintaxa Java: nil dacă nu se compilează (Kotlin prinde excepția și întoarce null).
        init?(user p: String, ci: Bool) {
            let o: NSRegularExpression.Options = ci ? [.caseInsensitive] : []
            guard let r = try? NSRegularExpression(pattern: TaskKit.icu(p), options: o) else { return nil }
            re = r
            whole = r
        }

        private static func hit(_ m: NSTextCheckingResult, _ ns: NSString) -> Hit {
            var g: [String] = []
            var i = 0
            while i < m.numberOfRanges {
                let r = m.range(at: i)
                g.append(r.location == NSNotFound ? "" : ns.substring(with: r))
                i += 1
            }
            return Hit(g: g, start: m.range.location, end: m.range.location + m.range.length)
        }

        /// `matchEntire` / `matches`: potrivire pe tot șirul (cu revenire până se acoperă tot).
        func entire(_ s: String) -> [String]? {
            let ns = s as NSString
            guard let m = whole.firstMatch(in: s, options: [.anchored], range: NSRange(location: 0, length: ns.length)) else { return nil }
            return Rx.hit(m, ns).g
        }

        func find(_ s: String) -> Hit? {
            let ns = s as NSString
            guard let m = re.firstMatch(in: s, options: [], range: NSRange(location: 0, length: ns.length)) else { return nil }
            return Rx.hit(m, ns)
        }

        func findAll(_ s: String) -> [Hit] {
            let ns = s as NSString
            return re.matches(in: s, options: [], range: NSRange(location: 0, length: ns.length)).map { Rx.hit($0, ns) }
        }

        func has(_ s: String) -> Bool { find(s) != nil }

        /// `replace(input, transform)`: înlocuiește toate potrivirile, textul pus e literal.
        func replace(_ s: String, _ f: (Hit) -> String) -> String {
            let ns = s as NSString
            var out = ""
            var last = 0
            for m in re.matches(in: s, options: [], range: NSRange(location: 0, length: ns.length)) {
                out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
                out += f(Rx.hit(m, ns))
                last = m.range.location + m.range.length
            }
            out += ns.substring(from: last)
            return out
        }

        func replace(_ s: String, with lit: String) -> String { replace(s) { _ in lit } }

        /// `replaceFirst(input, replacement)` cu înlocuire literală (valorile puse nu conțin „$” sau „\”).
        func replaceFirst(_ s: String, with lit: String) -> String {
            guard let h = find(s) else { return s }
            let ns = s as NSString
            return ns.substring(to: h.start) + lit + ns.substring(from: h.end)
        }

        /// `split(regex)` din Kotlin: păstrează șirurile goale de la capete.
        func split(_ s: String) -> [String] {
            let ns = s as NSString
            let ms = re.matches(in: s, options: [], range: NSRange(location: 0, length: ns.length))
            if ms.isEmpty { return [s] }
            var out: [String] = []
            var last = 0
            for m in ms {
                out.append(ns.substring(with: NSRange(location: last, length: m.range.location - last)))
                last = m.range.location + m.range.length
            }
            out.append(ns.substring(from: last))
            return out
        }
    }

    // ---- aritmetica Int de 32 de biți din Kotlin (depășirea e ciclică, nu eroare) ----

    static func add32(_ a: Int, _ b: Int) -> Int { Int(Int32(truncatingIfNeeded: a &+ b)) }
    static func mul32(_ a: Int, _ b: Int) -> Int { Int(Int32(truncatingIfNeeded: a &* b)) }

    /// `DateX.addDays` / `addMonths` / `addYears` cu Int pe 32 de biți ca în Kotlin (la valori uriașe depășirea e ciclică).
    static func addDays32(_ date: String, _ n: Int) -> String {
        guard let e = DateX.ed(date) else { return date }
        return DateX.addDays(date, add32(e, n) - e)
    }

    static func addMonths32(_ date: String, _ n: Int) -> String {
        guard let c = DateX.parse(date) else { return date }
        let base = c.y * 12 + (c.m - 1)
        return DateX.addMonths(date, add32(base, n) - base)
    }

    static func addYears32(_ date: String, _ n: Int) -> String { addMonths32(date, mul32(n, 12)) }

    // ---- din sintaxa java.util.regex (JDK 21) în cea ICU ----

    private static let javaWS = " \\t\\n\\x0B\\f\\r"
    /// `\b` din JDK 19+: limită de cuvânt ASCII, ca `\w`.
    private static let boundary = "(?:(?<=[A-Za-z0-9_])(?![A-Za-z0-9_])|(?<![A-Za-z0-9_])(?=[A-Za-z0-9_]))"
    private static let nonBoundary = "(?:(?<=[A-Za-z0-9_])(?=[A-Za-z0-9_])|(?<![A-Za-z0-9_])(?![A-Za-z0-9_]))"
    /// Clasele POSIX din Java sunt ASCII (în ICU `\p{Alpha}` e Unicode).
    private static let posix: [String: String] = [
        "Lower": "a-z", "Upper": "A-Z", "ASCII": "\\x00-\\x7F", "Alpha": "a-zA-Z", "Digit": "0-9", "Alnum": "a-zA-Z0-9",
        "Punct": "!-/:-@\\[-`\\{-~", "Graph": "!-~", "Print": " -~", "Blank": " \\t", "Cntrl": "\\x00-\\x1F\\x7F",
        "XDigit": "0-9a-fA-F", "Space": javaWS,
    ]

    /// Traduce un regex java.util.regex într-unul ICU cu aceleași potriviri: `\s \d \w \b` ASCII, „.” fără terminatorii de linie Java,
    /// `[:alpha:]` ca simplă mulțime de caractere (ca în Java), clasele POSIX ASCII, șablonul gol.
    static func icu(_ pattern: String) -> String {
        if pattern.isEmpty { return "(?:)" }
        let u = Array(pattern.unicodeScalars)
        var res = ""
        var depth = 0
        var brace = false
        var i = 0
        while i < u.count {
            let c = u[i]
            if c == "\\" {
                if i + 1 >= u.count { res.unicodeScalars.append(c); i += 1; continue }
                let n = u[i + 1]
                switch n {
                case "Q":
                    var j = i + 2
                    res += "\\Q"
                    while j < u.count {
                        if u[j] == "\\" && j + 1 < u.count && u[j + 1] == "E" { res += "\\E"; j += 2; break }
                        res.unicodeScalars.append(u[j])
                        j += 1
                    }
                    i = j
                    continue
                case "s": res += depth > 0 ? javaWS : "[" + javaWS + "]"
                case "S": res += "[^" + javaWS + "]"
                case "d": res += depth > 0 ? "0-9" : "[0-9]"
                case "D": res += "[^0-9]"
                case "w": res += depth > 0 ? "A-Za-z0-9_" : "[A-Za-z0-9_]"
                case "W": res += "[^A-Za-z0-9_]"
                case "b" where depth == 0: res += boundary
                case "B" where depth == 0: res += nonBoundary
                case "p", "P":
                    if i + 2 < u.count && u[i + 2] == "{", let close = u[(i + 3)...].firstIndex(of: "}") {
                        var name = ""
                        name.unicodeScalars.append(contentsOf: u[(i + 3)..<close])
                        if let body = posix[name] {
                            res += n == "P" ? "[^" + body + "]" : (depth > 0 ? body : "[" + body + "]")
                            i = close + 1
                            continue
                        }
                    }
                    res += "\\"
                    res.unicodeScalars.append(n)
                default:
                    res += "\\"
                    res.unicodeScalars.append(n)
                }
                i += 2
            } else if c == "[" {
                depth += 1
                res += "["
                if i + 1 < u.count && u[i + 1] == ":" { res += "\\" }
                i += 1
            } else if c == "]" && depth > 0 {
                depth -= 1
                res += "]"
                i += 1
            } else if c == "." && depth == 0 {
                res += DOT
                i += 1
            } else if c == "{" && depth == 0 {
                brace = true
                res += "{"
                i += 1
            } else if c == "}" && depth == 0 {
                // în Java un „}” fără „{” e literal; ICU îl respinge
                res += brace ? "}" : "\\}"
                brace = false
                i += 1
            } else {
                res.unicodeScalars.append(c)
                i += 1
            }
        }
        return res
    }

    // ---- comparații și tăieri pe unități UTF-16 ----

    /// `String.compareTo`: ordinea lexicografică a unităților UTF-16 (doar semnul contează).
    static func cmp(_ a: String, _ b: String) -> Int {
        var i = a.utf16.makeIterator()
        var j = b.utf16.makeIterator()
        while true {
            let x = i.next()
            let y = j.next()
            if x == nil && y == nil { return 0 }
            guard let p = x else { return -1 }
            guard let q = y else { return 1 }
            if p != q { return p < q ? -1 : 1 }
        }
    }

    static func cmpInt(_ a: Int, _ b: Int) -> Int { a < b ? -1 : (a > b ? 1 : 0) }

    /// Egalitate exactă pe unități (Swift `==` ține cont de echivalența canonică Unicode, Kotlin nu).
    static func eq(_ a: String, _ b: String) -> Bool { a.utf16.elementsEqual(b.utf16) }
    static func starts(_ s: String, _ p: String) -> Bool { s.utf16.starts(with: p.utf16) }
    static func ends(_ s: String, _ p: String) -> Bool {
        let a = Array(s.utf16)
        let b = Array(p.utf16)
        return a.count >= b.count && Array(a[(a.count - b.count)...]) == b
    }
    static func len(_ s: String) -> Int { s.utf16.count }

    /// `substring(from, to)` pe unități UTF-16; indicii se limitează la șir (Kotlin ar fi aruncat excepție).
    static func sub(_ s: String, _ from: Int, _ to: Int? = nil) -> String {
        let u = Array(s.utf16)
        let a = max(0, min(from, u.count))
        let b = max(a, min(to ?? u.count, u.count))
        return String(decoding: u[a..<b], as: UTF16.self)
    }

    static func take(_ s: String, _ n: Int) -> String { sub(s, 0, max(0, n)) }

    /// Prefixul de spații și taburi (`takeWhile { it == ' ' || it == '\t' }`).
    static func lead(_ s: String) -> String {
        var n = 0
        for u in s.utf16 { if u == 32 || u == 9 { n += 1 } else { break } }
        return take(s, n)
    }

    /// `Char.isWhitespace()` din Kotlin: Character.isWhitespace || Character.isSpaceChar.
    static func isWS(_ c: UInt32) -> Bool {
        switch c {
        case 0x09...0x0D, 0x1C...0x20, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000: return true
        default: return false
        }
    }

    static func isBlank(_ s: String) -> Bool { !s.unicodeScalars.contains { !isWS($0.value) } }

    static func trimStart(_ s: String) -> String {
        let u = s.unicodeScalars
        var a = u.startIndex
        while a < u.endIndex && isWS(u[a].value) { a = u.index(after: a) }
        return String(u[a..<u.endIndex])
    }

    static func trimEnd(_ s: String) -> String {
        let u = s.unicodeScalars
        var b = u.endIndex
        while b > u.startIndex && isWS(u[u.index(before: b)].value) { b = u.index(before: b) }
        return String(u[u.startIndex..<b])
    }

    static func trim(_ s: String) -> String { trimEnd(trimStart(s)) }

    /// Kotlin `lowercase()` (Locale.ROOT).
    static func lower(_ s: String) -> String { KU.lower(s) }

    /// `split("\n")` din Kotlin, pe unități UTF-16: nu se oprește la „\r\n” (în Swift e un singur caracter, iar `components(separatedBy:)` nu-l desparte).
    static func nl(_ s: String) -> [String] {
        s.utf16.split(separator: 10, omittingEmptySubsequences: false).map { String(decoding: $0, as: UTF16.self) }
    }

    /// `String.lines()` din Kotlin: desparte la CRLF, LF sau CR și păstrează ultima linie (poate fi goală).
    static func kLines(_ s: String) -> [String] {
        var out: [String] = []
        var cur = String.UnicodeScalarView()
        var skipLF = false
        for c in s.unicodeScalars {
            if skipLF && c == "\n" { skipLF = false; continue }
            skipLF = false
            if c == "\r" { out.append(String(cur)); cur = String.UnicodeScalarView(); skipLF = true }
            else if c == "\n" { out.append(String(cur)); cur = String.UnicodeScalarView() }
            else { cur.append(c) }
        }
        out.append(String(cur))
        return out
    }

    // ---- ignoreCase ca în Kotlin (pe unități UTF-16, cu corespondențele simple de majuscule/minuscule) ----

    private static func upper16(_ u: UInt16) -> UInt16 {
        if u < 128 { return (u >= 97 && u <= 122) ? u - 32 : u }
        guard let sc = Unicode.Scalar(u) else { return u }
        let m = sc.properties.uppercaseMapping.unicodeScalars
        if m.count == 1, let f = m.first, f.value <= 0xFFFF { return UInt16(f.value) }
        return u
    }

    private static func lower16(_ u: UInt16) -> UInt16 {
        if u < 128 { return (u >= 65 && u <= 90) ? u + 32 : u }
        if u == 0x130 { return 0x69 }
        guard let sc = Unicode.Scalar(u) else { return u }
        let m = sc.properties.lowercaseMapping.unicodeScalars
        if m.count == 1, let f = m.first, f.value <= 0xFFFF { return UInt16(f.value) }
        return u
    }

    private static func ciUnit(_ a: UInt16, _ b: UInt16) -> Bool {
        if a == b { return true }
        let x = upper16(a)
        let y = upper16(b)
        return x == y || lower16(x) == lower16(y)
    }

    /// `equals(other, ignoreCase = true)`.
    static func eqIC(_ a: String, _ b: String) -> Bool {
        let x = Array(a.utf16)
        let y = Array(b.utf16)
        if x.count != y.count { return false }
        var i = 0
        while i < x.count { if !ciUnit(x[i], y[i]) { return false }; i += 1 }
        return true
    }

    /// `contains(other, ignoreCase = true)`.
    static func containsIC(_ s: String, _ p: String) -> Bool {
        let x = Array(s.utf16)
        let y = Array(p.utf16)
        if y.isEmpty { return true }
        if y.count > x.count { return false }
        var i = 0
        while i + y.count <= x.count {
            var k = 0
            while k < y.count && ciUnit(x[i + k], y[k]) { k += 1 }
            if k == y.count { return true }
            i += 1
        }
        return false
    }

    // ---- numere ----

    private static func digit(_ u: UInt16) -> Int {
        if u >= 48 && u <= 57 { return Int(u) - 48 }
        guard u >= 128, let sc = Unicode.Scalar(u), sc.properties.numericType == .decimal, let v = sc.properties.numericValue else { return -1 }
        return Int(v)
    }

    /// Kotlin `String.toIntOrNull()`: semn opțional, cifre zecimale Unicode, în intervalul Int32.
    static func toIntOrNull(_ s: String) -> Int? {
        let u = Array(s.utf16)
        if u.isEmpty { return nil }
        var i = 0
        var neg = false
        if u[0] < 48 {
            if u.count == 1 { return nil }
            if u[0] == 45 { neg = true } else if u[0] != 43 { return nil }
            i = 1
        }
        var v: Int64 = 0
        while i < u.count {
            let d = digit(u[i])
            if d < 0 { return nil }
            v = v * 10 + Int64(d)
            if v > 2147483648 { return nil }
            i += 1
        }
        if neg { return Int(-v) }
        return v > 2147483647 ? nil : Int(v)
    }

    /// Kotlin `String.toInt()`: ca `toIntOrNull`, dar aruncă NumberFormatException (aici QueryError cu același mesaj).
    static func toInt(_ s: String) throws -> Int {
        guard let v = toIntOrNull(s) else { throw QueryError(message: "For input string: \"" + s + "\"") }
        return v
    }

    // ---- sortare stabilă ----

    /// `sortedWith`: sortare stabilă după un comparator (negativ / 0 / pozitiv).
    static func stable<T>(_ a: [T], _ c: (T, T) -> Int) -> [T] {
        let idx = Array(0..<a.count).sorted { i, j in
            let r = c(a[i], a[j])
            return r != 0 ? r < 0 : i < j
        }
        return idx.map { a[$0] }
    }

    /// Cheie exactă (pe unități UTF-16) pentru dicționare: un `Dictionary<String, _>` din Swift ar contopi șirurile canonic echivalente.
    struct K16: Hashable {
        let u: [UInt16]
        init(_ s: String) { u = Array(s.utf16) }
    }

    /// `toString()` din Kotlin pentru valorile de proprietăți: liste „[a, b]”, numere ca Double.
    static func kstr(_ v: PV) -> String {
        switch v {
        case .s(let x): return x
        case .b(let x): return x ? "true" : "false"
        case .n(let x): return String(x)
        case .l(let a): return "[" + a.map { kstr($0) }.joined(separator: ", ") + "]"
        }
    }
}

private typealias Rx = TaskKit.Rx

/// O sarcină cu toate câmpurile ei. Sintaxa: `- [ ] text 📅 2026-12-31 ⏳ … 🛫 … ✅ … ➕ … ❌ …`, prioritate 🔺⏫🔼🔽⏬,
/// repetare `🔁 every week`, sau câmpuri de tip `[due:: 2026-12-31]`.
struct TaskX: Equatable {
    var path: String
    var line: Int
    var raw: String
    var indent: String
    var status: Character
    var desc: String
    var due: String?
    var scheduled: String?
    var start: String?
    var done: String?
    var created: String?
    var cancelled: String?
    /// 0 cea mai mare … 3 fără … 5 cea mai mică.
    var pri: Int
    var recur: String?
    var id: String?
    var depends: [String]
    var tags: [String]
    var heading: String

    var isDone: Bool { status == "x" || status == "X" }
    var isCancelled: Bool { status == "-" }
    var isOpen: Bool { !isDone && !isCancelled }
    var type: String { isDone ? "DONE" : (isCancelled ? "CANCELLED" : (status == "/" ? "IN_PROGRESS" : "TODO")) }

    /// Data după care se așază în agendă: scadența, altfel programarea, altfel începutul.
    var date: String? { due ?? scheduled ?? start }
}

enum TaskParse {
    static let priNames: [String] = ["highest", "high", "medium", "none", "low", "lowest"]
    static let priEmoji: [String] = ["🔺", "⏫", "🔼", "", "🔽", "⏬"]

    private static let S = TaskKit.S
    private static let D = TaskKit.D
    private static let DOT = TaskKit.DOT

    private static let lineRe = Rx(#"^(\#(S)*)([-*+]|\#(D)+[.)])\#(S)+\[(\#(DOT))\]\#(S)+(\#(DOT)*)$"#)
    private static let blockId = Rx(#"\#(S)+\^[A-Za-z0-9\-]+\#(S)*$"#)
    private static let END = #"(?=\#(S)*(?:📅|⏳|🛫|✅|➕|❌|🔺|⏫|🔼|🔽|⏬|🆔|⛔|🔁)|\#(S)*$)"#
    private static let dated = Rx(#"(📅|⏳|🛫|✅|➕|❌)\#(S)*(\#(D){4}-\#(D){2}-\#(D){2})"#)
    private static let dv = Rx(#"[\[(]\#(S)*(due|scheduled|start|completion|created|cancelled|priority|repeat)::\#(S)*([^\])]*?)\#(S)*[\])]"#)
    private static let priRe = Rx("🔺|⏫|🔼|🔽|⏬")
    private static let recRe = Rx(#"🔁\#(S)*(\#(DOT)*?)"# + END)
    private static let idRe = Rx(#"🆔\#(S)*([A-Za-z0-9_\-]+)"#)
    private static let depRe = Rx(#"⛔\#(S)*([A-Za-z0-9_\-]+(?:\#(S)*,\#(S)*[A-Za-z0-9_\-]+)*)"#)
    private static let tagRe = Rx(#"(?<![\p{L}\p{N}_/&#\\])#([\p{L}\p{N}_\-/]*\p{L}[\p{L}\p{N}_\-/]*)"#)
    private static let spaces = Rx(#"\#(S)+"#)

    static func isTask(_ raw: String) -> Bool { lineRe.entire(raw) != nil }

    static func parse(_ path: String, _ n: Int, _ raw: String, _ heading: String) -> TaskX? {
        guard let m = lineRe.entire(raw) else { return nil }
        var rest = blockId.replace(m[4], with: "")
        var f: [String: String] = [:]
        for x in dated.findAll(rest) {
            let k: String
            switch x.g[1] {
            case "📅": k = "due"
            case "⏳": k = "scheduled"
            case "🛫": k = "start"
            case "✅": k = "done"
            case "➕": k = "created"
            default: k = "cancelled"
            }
            f[k] = x.g[2]
        }
        rest = dated.replace(rest, with: " ")
        var pri = 3
        var recur: String? = nil
        for x in dv.findAll(rest) {
            let v = TaskKit.trim(x.g[2])
            switch x.g[1] {
            case "due": f["due"] = v
            case "scheduled": f["scheduled"] = v
            case "start": f["start"] = v
            case "completion": f["done"] = v
            case "created": f["created"] = v
            case "cancelled": f["cancelled"] = v
            case "priority":
                let low = TaskKit.lower(v)
                if let i = priNames.firstIndex(where: { TaskKit.eq($0, low) }) { pri = i }
            case "repeat": recur = TaskKit.isBlank(v) ? nil : v
            default: break
            }
        }
        rest = dv.replace(rest, with: " ")
        if let x = priRe.find(rest) { pri = priEmoji.firstIndex(where: { TaskKit.eq($0, x.value) }) ?? -1 }
        rest = priRe.replace(rest, with: " ")
        if let x = recRe.find(rest) {
            let r = TaskKit.trim(x.g[1])
            recur = TaskKit.isBlank(r) ? nil : r
        }
        rest = recRe.replace(rest, with: " ")
        let id: String? = idRe.find(rest)?.g[1]
        rest = idRe.replace(rest, with: " ")
        var deps: [String] = []
        if let x = depRe.find(rest) {
            deps = x.g[1].components(separatedBy: ",").map { TaskKit.trim($0) }.filter { !$0.isEmpty }
        }
        rest = depRe.replace(rest, with: " ")
        let desc = TaskKit.trim(spaces.replace(rest, with: " "))
        let tags = tagRe.findAll(desc).map { $0.g[1] }
        let st: Character = m[3].first ?? " "
        return TaskX(path: path, line: n, raw: raw, indent: m[1], status: st, desc: desc,
                     due: f["due"], scheduled: f["scheduled"], start: f["start"], done: f["done"], created: f["created"], cancelled: f["cancelled"],
                     pri: pri, recur: recur, id: id, depends: deps, tags: tags, heading: heading)
    }

    /// Toate sarcinile din vault (fără cele din blocuri de cod), cu titlul secțiunii în care se află.
    static func all(_ v: Vault) -> [TaskX] {
        var out: [TaskX] = []
        for p in v.paths {
            guard let info = v.info(p) else { continue }
            if info.tasks.isEmpty { continue }
            // aceeași împărțire ca în Md.parse (numerele de linie din info.tasks vin de acolo)
            let lines = (v.text(p) ?? "").lines
            for t in info.tasks {
                if t.line < 0 || t.line >= lines.count { continue }
                let raw = lines[t.line]
                let h: String = info.headings.last(where: { $0.line < t.line })?.text ?? ""
                if let x = parse(p, t.line, raw, h) { out.append(x) }
            }
        }
        return out
    }
}

/// Modificări pe linia unei sarcini; fiecare întoarce linia nouă.
enum TaskEdit {
    private static let S = TaskKit.S
    private static let D = TaskKit.D
    private static let DOT = TaskKit.DOT

    private static let head = Rx(#"^(\#(S)*(?:[-*+]|\#(D)+[.)])\#(S)+\[)(\#(DOT))(\]\#(S)+)(\#(DOT)*)$"#)
    private static let blockId = Rx(#"\#(S)+\^[A-Za-z0-9\-]+\#(S)*$"#)
    private static let emojiOf: [String: String] = ["due": "📅", "scheduled": "⏳", "start": "🛫", "done": "✅", "created": "➕", "cancelled": "❌"]
    private static let spaces2 = Rx(#"\#(S){2,}"#)
    private static let priAny = Rx("🔺|⏫|🔼|🔽|⏬")
    private static let recAny = Rx(#"🔁\#(S)*\#(DOT)*?(?=\#(S)*(?:📅|⏳|🛫|✅|➕|❌|🔺|⏫|🔼|🔽|⏬|🆔|⛔|🔁)|\#(S)*$)"#)

    static func setStatus(_ raw: String, _ ch: Character) -> String {
        guard let m = head.entire(raw) else { return raw }
        return m[1] + String(ch) + m[3] + m[4]
    }

    /// Taie spațiile duble rămase după ștergerea unui câmp (indentarea rămâne).
    private static func tidy(_ raw: String) -> String {
        guard let m = head.entire(raw) else { return raw }
        return m[1] + m[2] + m[3] + TaskKit.trimEnd(spaces2.replace(m[4], with: " "))
    }

    /// Adaugă `tok` la sfârșitul sarcinii, înainte de un eventual `^id` de bloc.
    private static func append(_ raw: String, _ tok: String) -> String {
        guard let b = blockId.find(raw) else { return TaskKit.trimEnd(raw) + " " + tok }
        return TaskKit.trimEnd(TaskKit.sub(raw, 0, b.start)) + " " + tok + TaskKit.sub(raw, b.start)
    }

    /// Pune (sau scoate, când `date` e nil) o dată: câmpul e `due`, `scheduled`, `start`, `done`, `created` sau `cancelled`.
    static func setDate(_ raw: String, _ field: String, _ date: String?) -> String {
        guard let e = emojiOf[field] else { return raw }
        let re = Rx(NSRegularExpression.escapedPattern(for: e) + #"\#(S)*\#(D){4}-\#(D){2}-\#(D){2}"#)
        let key = field == "done" ? "completion" : field
        let dvRe = Rx(#"[\[(]\#(S)*"# + key + #"::\#(S)*[^\])]*?\#(S)*[\])]"#)
        if re.has(raw) {
            guard let d = date else { return tidy(re.replace(raw, with: "")) }
            return re.replaceFirst(raw, with: e + " " + d)
        }
        if dvRe.has(raw) {
            guard let d = date else { return tidy(dvRe.replace(raw, with: "")) }
            return dvRe.replace(raw, with: "[" + key + ":: " + d + "]")
        }
        guard let d = date else { return raw }
        return append(raw, e + " " + d)
    }

    static func setPriority(_ raw: String, _ pri: Int) -> String {
        let e: String = (pri >= 0 && pri < TaskParse.priEmoji.count) ? TaskParse.priEmoji[pri] : ""
        if priAny.has(raw) { return e.isEmpty ? tidy(priAny.replace(raw, with: "")) : priAny.replace(raw, with: e) }
        return e.isEmpty ? raw : append(raw, e)
    }

    static func setRecur(_ raw: String, _ rule: String?) -> String {
        let blank = rule == nil || TaskKit.isBlank(rule ?? "")
        if recAny.has(raw) {
            if blank { return tidy(recAny.replace(raw, with: "")) }
            return recAny.replace(raw, with: "🔁 " + TaskKit.trim(rule ?? ""))
        }
        return blank ? raw : append(raw, "🔁 " + TaskKit.trim(rule ?? ""))
    }

    /// Bifează sau debifează. La bifare: stare `x`, data `✅`, iar o sarcină repetitivă primește următoarea apariție sub ea.
    static func toggle(_ raw: String, _ today: String, _ doneDate: Bool, _ recur: Bool) -> [String] {
        guard let t = TaskParse.parse("", 0, raw, "") else { return [raw] }
        if t.isDone { return [setDate(setStatus(raw, " "), "done", nil)] }
        var s = setDate(setStatus(raw, "x"), "cancelled", nil)
        if doneDate { s = setDate(s, "done", today) }
        var out = [s]
        if recur && t.recur != nil, let n = nextOccurrence(raw, t, today) { out.append(n) }
        return out
    }

    static func nextOccurrence(_ raw: String, _ t: TaskX, _ today: String) -> String? {
        guard let rs = t.recur, let rule = Recur.parse(rs) else { return nil }
        let base = t.date ?? today
        let ref = rule.whenDone ? today : base
        let nb = Recur.next(rule, ref)
        guard let e1 = DateX.ed(nb), let e0 = DateX.ed(base) else { return nil }
        let delta = TaskKit.add32(e1, -e0)
        var s = setDate(setDate(setStatus(raw, " "), "done", nil), "cancelled", nil)
        var any = false
        let fields: [(String, String?)] = [("due", t.due), ("scheduled", t.scheduled), ("start", t.start)]
        for (f, v) in fields {
            if let x = v { s = setDate(s, f, TaskKit.addDays32(x, delta)); any = true }
        }
        if !any { s = setDate(s, "due", nb) }
        return s
    }
}

/// Regula de repetare: „every day / 3 days / weekday / week on Monday, Friday / month on the 15th / year [when done]".
struct Rule: Equatable {
    var unit: Character
    var n: Int
    var days: [Int]
    var dom: Int
    var weekdaysOnly: Bool
    var whenDone: Bool
}

enum Recur {
    private static let S = TaskKit.S
    private static let D = TaskKit.D
    private static let DOT = TaskKit.DOT

    private static let names: [String] = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]
    private static let nUnit = Rx(#"^(\#(D)+)?\#(S)*(day|week|month|year)s?(?:\#(S)+on\#(S)+(\#(DOT)+))?$"#)
    private static let sepRe = Rx(#"\#(S)*(?:,|&|\band\b)\#(S)*"#)
    private static let domRe = Rx(#"^(?:the\#(S)+)?(\#(D){1,2})(?:st|nd|rd|th)?$"#)

    private static func days(_ s: String) -> [Int]? {
        var out: [Int] = []
        for p in sepRe.split(s) {
            let w = TaskKit.trim(p)
            if TaskKit.len(w) < 3 { return nil }
            let k = TaskKit.sub(w, 0, 3)
            guard let i = names.firstIndex(where: { TaskKit.eq($0, k) }) else { return nil }
            out.append(i + 1)
        }
        return out.isEmpty ? nil : out.sorted()
    }

    private static func dom(_ s: String) -> Int? {
        let t = TaskKit.trim(s)
        if t == "last" || t == "the last" || t == "last day" { return -1 }
        guard let m = domRe.entire(t) else { return nil }
        guard let d = Int(m[1]) else { return nil }
        return (d >= 1 && d <= 31) ? d : nil
    }

    static func parse(_ src: String) -> Rule? {
        var t = TaskKit.lower(TaskKit.trim(src))
        let whenDone = TaskKit.ends(t, "when done")
        if whenDone { t = TaskKit.trim(TaskKit.sub(t, 0, TaskKit.len(t) - 9)) }
        switch t {
        case "daily": t = "every day"
        case "weekly": t = "every week"
        case "monthly": t = "every month"
        case "yearly", "annually": t = "every year"
        default: break
        }
        if !TaskKit.starts(t, "every") { return nil }
        t = TaskKit.trim(TaskKit.sub(t, 5))
        if t == "weekday" { return Rule(unit: "d", n: 1, days: [], dom: 0, weekdaysOnly: true, whenDone: whenDone) }
        if let m = nUnit.entire(t) {
            let n = max(TaskKit.toIntOrNull(m[1]) ?? 1, 1)
            let u: Character = m[2].first ?? "d"
            let tail = m[3]
            var ds: [Int] = []
            var dm = 0
            if !tail.isEmpty {
                if u == "w" {
                    guard let x = days(tail) else { return nil }
                    ds = x
                } else if u == "m" {
                    guard let x = dom(tail) else { return nil }
                    dm = x
                } else { return nil }
            }
            return Rule(unit: u, n: n, days: ds, dom: dm, weekdaysOnly: false, whenDone: whenDone)
        }
        guard let ds = days(t) else { return nil }
        return Rule(unit: "w", n: 1, days: ds, dom: 0, weekdaysOnly: false, whenDone: whenDone)
    }

    static func next(_ r: Rule, _ ref: String) -> String {
        if r.weekdaysOnly {
            var d = DateX.addDays(ref, 1)
            while DateX.weekday(d) >= 6 { d = DateX.addDays(d, 1) }
            return d
        }
        if r.unit == "d" { return TaskKit.addDays32(ref, r.n) }
        if r.unit == "w" {
            if r.days.isEmpty { return TaskKit.addDays32(ref, TaskKit.mul32(7, r.n)) }
            let wk = DateX.startOfWeek(ref)
            var d = DateX.addDays(ref, 1)
            var i = 0
            while i < 14 {
                if r.days.contains(DateX.weekday(d)) { break }
                d = DateX.addDays(d, 1)
                i += 1
            }
            if r.n > 1 && !TaskKit.eq(DateX.startOfWeek(d), wk) { d = TaskKit.addDays32(d, TaskKit.mul32(7, r.n - 1)) }
            return d
        }
        if r.unit == "m" {
            let d = TaskKit.addMonths32(ref, r.n)
            if r.dom == 0 { return d }
            guard let c = DateX.parse(d) else { return d }
            let last = DateX.daysIn(c.y, c.m)
            let day = r.dom == -1 ? last : min(r.dom, last)
            return DateX.pad(c.y, 4) + "-" + DateX.pad(c.m, 2) + "-" + DateX.pad(day, 2)
        }
        return TaskKit.addYears32(ref, r.n)
    }
}

/// Interogări de sarcini, câte un filtru pe linie (sau separate prin „;"), plus `sort by`, `group by`, `limit`.
struct TQuery {
    var filters: [(TaskX) -> Bool]
    var sorts: [(String, Bool)]
    var group: String?
    var groupReverse: Bool
    var limit: Int?
    var error: String?
}

enum TaskQuery {
    private static let S = TaskKit.S
    private static let D = TaskKit.D
    private static let W = TaskKit.W
    private static let DOT = TaskKit.DOT

    private static let dateFields: [String] = ["due", "scheduled", "start", "created", "done", "cancelled"]
    private static let ranks: [String: Int] = ["highest": 0, "high": 1, "medium": 2, "none": 3, "low": 4, "lowest": 5]
    private static let sortRe = Rx(#"^sort by\#(S)+([A-Za-z0-9_.]+)(\#(S)+reverse)?$"#)
    private static let groupRe = Rx(#"^group by\#(S)+([A-Za-z0-9_.]+)(\#(S)+reverse)?$"#)
    private static let limitRe = Rx(#"^limit(?: to)?\#(S)+(\#(D)+)(?:\#(S)+tasks?)?$"#)
    private static let wsRe = Rx(#"\#(S)+"#)
    private static let orRe = Rx(#"\#(S)+OR\#(S)+"#)
    private static let priorityRe = Rx(#"^priority\#(S)+(is not|is|above|below)\#(S)+(\#(W)+)$"#, ci: true)
    private static let statusRe = Rx(#"^status\.type\#(S)+(is|is not)\#(S)+(\#(W)+)$"#, ci: true)
    private static let textRe = Rx(#"^(path|filename|folder|heading|description|tags?)\#(S)+(includes?|does not include|do not include|regex matches|regex does not match)\#(S)+(\#(DOT)+)$"#, ci: true)
    private static let slashRe = Rx(#"^/(\#(DOT)*)/([i]?)$"#)

    private static func fieldOf(_ t: TaskX, _ f: String) -> String? {
        switch f {
        case "due": return t.due
        case "scheduled": return t.scheduled
        case "start": return t.start
        case "created": return t.created
        case "done": return t.done
        case "cancelled": return t.cancelled
        default: return nil
        }
    }

    /// O dată sau un interval din limbaj natural: întoarce (de la, până la) sau nil.
    private static func range(_ phrase: String, _ today: String) -> (String, String)? {
        let p = TaskKit.lower(TaskKit.trim(phrase))
        switch p {
        case "this week": return (DateX.startOfWeek(today), DateX.endOfWeek(today))
        case "next week":
            let s = DateX.addDays(DateX.startOfWeek(today), 7)
            return (s, DateX.addDays(s, 6))
        case "last week":
            let s = DateX.addDays(DateX.startOfWeek(today), -7)
            return (s, DateX.addDays(s, 6))
        case "this month": return (DateX.startOfMonth(today), DateX.endOfMonth(today))
        case "next month":
            let s = DateX.startOfMonth(DateX.addMonths(DateX.startOfMonth(today), 1))
            return (s, DateX.endOfMonth(s))
        case "last month":
            let s = DateX.startOfMonth(DateX.addMonths(DateX.startOfMonth(today), -1))
            return (s, DateX.endOfMonth(s))
        case "this year": return (DateX.startOfYear(today), DateX.endOfYear(today))
        default: break
        }
        let d: String
        if DateX.parse(p) != nil { d = p }
        else if let n = DateX.natural(p, today) { d = n }
        else { return nil }
        return (d, d)
    }

    private static func dateFilter(_ f: String, _ rest: String, _ today: String) -> ((TaskX) -> Bool)? {
        let r = TaskKit.trim(rest)
        let lower = TaskKit.lower(r)
        func on(_ a: String, _ b: String) -> (TaskX) -> Bool {
            return { (t: TaskX) -> Bool in
                guard let x = fieldOf(t, f) else { return false }
                return TaskKit.cmp(x, a) >= 0 && TaskKit.cmp(x, b) <= 0
            }
        }
        if TaskKit.starts(lower, "on or before ") {
            guard let x = range(TaskKit.sub(r, 13), today) else { return nil }
            return { (t: TaskX) -> Bool in
                guard let y = fieldOf(t, f) else { return false }
                return TaskKit.cmp(y, x.1) <= 0
            }
        }
        if TaskKit.starts(lower, "on or after ") {
            guard let x = range(TaskKit.sub(r, 12), today) else { return nil }
            return { (t: TaskX) -> Bool in
                guard let y = fieldOf(t, f) else { return false }
                return TaskKit.cmp(y, x.0) >= 0
            }
        }
        if TaskKit.starts(lower, "before ") {
            guard let x = range(TaskKit.sub(r, 7), today) else { return nil }
            return { (t: TaskX) -> Bool in
                guard let y = fieldOf(t, f) else { return false }
                return TaskKit.cmp(y, x.0) < 0
            }
        }
        if TaskKit.starts(lower, "after ") {
            guard let x = range(TaskKit.sub(r, 6), today) else { return nil }
            return { (t: TaskX) -> Bool in
                guard let y = fieldOf(t, f) else { return false }
                return TaskKit.cmp(y, x.1) > 0
            }
        }
        if TaskKit.starts(lower, "in ") && TaskKit.len(r) > 3 {
            let parts = wsRe.split(TaskKit.trim(TaskKit.sub(r, 3)))
            if parts.count == 2 {
                guard let a = range(parts[0], today) else { return nil }
                guard let b = range(parts[1], today) else { return nil }
                return on(a.0, b.1)
            }
            guard let x = range(TaskKit.sub(r, 3), today) else { return nil }
            return on(x.0, x.1)
        }
        let body = TaskKit.starts(lower, "on ") ? TaskKit.sub(r, 3) : r
        guard let x = range(body, today) else { return nil }
        return on(x.0, x.1)
    }

    private static func single(_ f0: String, _ today: String) -> ((TaskX) -> Bool)? {
        let f = TaskKit.trim(f0)
        let l = TaskKit.lower(f)
        switch l {
        case "done": return { (t: TaskX) -> Bool in t.isDone }
        case "not done": return { (t: TaskX) -> Bool in !t.isDone }
        case "cancelled", "canceled": return { (t: TaskX) -> Bool in t.isCancelled }
        case "not cancelled", "not canceled": return { (t: TaskX) -> Bool in !t.isCancelled }
        case "overdue": return { (t: TaskX) -> Bool in t.isOpen && TaskKit.cmp(t.due ?? "9999", today) < 0 }
        case "no due date": return { (t: TaskX) -> Bool in t.due == nil }
        case "has due date": return { (t: TaskX) -> Bool in t.due != nil }
        case "no scheduled date": return { (t: TaskX) -> Bool in t.scheduled == nil }
        case "has scheduled date": return { (t: TaskX) -> Bool in t.scheduled != nil }
        case "no start date": return { (t: TaskX) -> Bool in t.start == nil }
        case "has start date": return { (t: TaskX) -> Bool in t.start != nil }
        case "no done date": return { (t: TaskX) -> Bool in t.done == nil }
        case "has done date": return { (t: TaskX) -> Bool in t.done != nil }
        case "no created date": return { (t: TaskX) -> Bool in t.created == nil }
        case "has created date": return { (t: TaskX) -> Bool in t.created != nil }
        case "no tags": return { (t: TaskX) -> Bool in t.tags.isEmpty }
        case "has tags": return { (t: TaskX) -> Bool in !t.tags.isEmpty }
        case "is recurring": return { (t: TaskX) -> Bool in t.recur != nil }
        case "is not recurring": return { (t: TaskX) -> Bool in t.recur == nil }
        case "has id": return { (t: TaskX) -> Bool in t.id != nil }
        case "is blocked", "is not blocked":
            let want = l == "is blocked"
            return { (t: TaskX) -> Bool in (!t.depends.isEmpty) == want }
        default: break
        }
        for df in dateFields {
            if TaskKit.starts(l, df + " ") { return dateFilter(df, TaskKit.sub(f, df.utf16.count + 1), today) }
            if l == df { return nil }
        }
        if let m = priorityRe.entire(f) {
            guard let k = ranks[TaskKit.lower(m[2])] else { return nil }
            switch TaskKit.lower(m[1]) {
            case "is": return { (t: TaskX) -> Bool in t.pri == k }
            case "is not": return { (t: TaskX) -> Bool in t.pri != k }
            case "above": return { (t: TaskX) -> Bool in t.pri < k }
            default: return { (t: TaskX) -> Bool in t.pri > k }
            }
        }
        if let m = statusRe.entire(f) {
            let k = m[2].uppercased()
            if TaskKit.lower(m[1]) == "is" { return { (t: TaskX) -> Bool in TaskKit.eq(t.type, k) } }
            return { (t: TaskX) -> Bool in !TaskKit.eq(t.type, k) }
        }
        if let m = textRe.entire(f) {
            let what = TaskKit.lower(m[1])
            let op = TaskKit.lower(m[2])
            let arg = TaskKit.trim(m[3])
            let isRegex = TaskKit.starts(op, "regex")
            let neg = op.contains("not")
            let rx: Rx?
            if isRegex {
                guard let mm = slashRe.entire(arg) else { return nil }
                guard let r = Rx(user: mm[1], ci: mm[2] == "i") else { return nil }
                rx = r
            } else { rx = nil }
            let test: (String) -> Bool = { (s: String) -> Bool in
                if let r = rx { return r.has(s) }
                return TaskKit.containsIC(s, arg)
            }
            return { (t: TaskX) -> Bool in
                let hit: Bool
                switch what {
                case "path": hit = test(t.path)
                case "filename": hit = test(Md.baseName(t.path))
                case "folder": hit = test(t.path.beforeLast("/", ""))
                case "heading": hit = test(t.heading)
                case "description": hit = test(t.desc)
                default: hit = t.tags.contains(where: { test("#" + $0) || test($0) })
                }
                return neg ? !hit : hit
            }
        }
        return nil
    }

    private static func orOf(_ line: String, _ today: String) -> ((TaskX) -> Bool)? {
        let parts = orRe.split(line)
        var fs: [(TaskX) -> Bool] = []
        for p0 in parts {
            var p = TaskKit.trim(p0)
            var neg = false
            if TaskKit.starts(p, "NOT ") { neg = true; p = TaskKit.sub(p, 4) }
            guard let f = single(p, today) else { return nil }
            if neg { fs.append({ (t: TaskX) -> Bool in !f(t) }) } else { fs.append(f) }
        }
        return { (t: TaskX) -> Bool in fs.contains(where: { $0(t) }) }
    }

    /// Kotlin aruncă NumberFormatException la `limit` peste Int32; aici ajunge ca eroare (Commands.run o prinde și dă Fail).
    static func parse(_ src: String, _ today: String) throws -> TQuery {
        var filters: [(TaskX) -> Bool] = []
        var sorts: [(String, Bool)] = []
        var group: String? = nil
        var groupRev = false
        var limit: Int? = nil
        for raw in src.components(separatedBy: CharacterSet(charactersIn: "\n;")) {
            let l = TaskKit.trim(raw)
            if l.isEmpty { continue }
            let low = TaskKit.lower(l)
            if let ms = sortRe.entire(low) { sorts.append((ms[1], !ms[2].isEmpty)); continue }
            if let mg = groupRe.entire(low) { group = mg[1]; groupRev = !mg[2].isEmpty; continue }
            if let ml = limitRe.entire(low) { limit = try TaskKit.toInt(ml[1]); continue }
            if TaskKit.starts(low, "hide ") || TaskKit.starts(low, "show ") || low == "explain" { continue }
            guard let f = orOf(l, today) else { return TQuery(filters: [], sorts: [], group: nil, groupReverse: false, limit: nil, error: l) }
            filters.append(f)
        }
        return TQuery(filters: filters, sorts: sorts, group: group, groupReverse: groupRev, limit: limit, error: nil)
    }

    static func key(_ t: TaskX, _ k: String) -> String {
        switch k {
        case "due": return t.due ?? "9999-99-99"
        case "scheduled": return t.scheduled ?? "9999-99-99"
        case "start": return t.start ?? "9999-99-99"
        case "created": return t.created ?? "9999-99-99"
        case "done": return t.done ?? "9999-99-99"
        case "priority": return String(t.pri)
        case "path": return TaskKit.lower(t.path)
        case "filename": return TaskKit.lower(Md.baseName(t.path))
        case "description": return TaskKit.lower(t.desc)
        case "status", "status.type": return (t.isOpen ? "0" : "1") + t.type
        case "heading": return TaskKit.lower(t.heading)
        default: return ""
        }
    }

    static func groupName(_ t: TaskX, _ k: String) -> [String] {
        switch k {
        case "path": return [t.path]
        case "filename": return [Md.baseName(t.path)]
        case "folder": return [t.path.beforeLast("/", "")]
        case "heading": return [t.heading]
        case "due": return [t.due ?? ""]
        case "scheduled": return [t.scheduled ?? ""]
        case "start": return [t.start ?? ""]
        case "done": return [t.done ?? ""]
        case "priority": return [TaskParse.priNames[t.pri]]
        case "status", "status.type": return [t.type]
        case "tags": return t.tags.isEmpty ? [""] : t.tags.map { "#" + $0 }
        default: return [""]
        }
    }

    /// Rulează și întoarce grupele (nume, sarcini); fără `group by` e o singură grupă cu numele "".
    static func run(_ v: Vault, _ q: TQuery, _ today: String) -> [(String, [TaskX])] {
        var ts: [TaskX] = TaskParse.all(v).filter { t in q.filters.allSatisfy { $0(t) } }
        for (k, rev) in q.sorts.reversed() {
            ts = TaskKit.stable(ts) { (a: TaskX, b: TaskX) -> Int in
                let c = TaskKit.cmp(key(a, k), key(b, k))
                return rev ? -c : c
            }
        }
        if q.sorts.isEmpty {
            ts = TaskKit.stable(ts) { (a: TaskX, b: TaskX) -> Int in
                let c = TaskKit.cmp(a.path, b.path)
                return c != 0 ? c : TaskKit.cmpInt(a.line, b.line)
            }
        }
        if let l = q.limit { ts = Array(ts.prefix(max(0, l))) }
        guard let g = q.group else { return [("", ts)] }
        var names: [String] = []
        var lists: [[TaskX]] = []
        var at: [TaskKit.K16: Int] = [:]
        for t in ts {
            for n in groupName(t, g) {
                let k = TaskKit.K16(n)
                if let i = at[k] { lists[i].append(t) } else { at[k] = names.count; names.append(n); lists.append([t]) }
            }
        }
        var order: [Int] = Array(0..<names.count)
        if g == "priority" {
            order = TaskKit.stable(order) { (a: Int, b: Int) -> Int in
                TaskKit.cmpInt(TaskParse.priNames.firstIndex(where: { TaskKit.eq($0, names[a]) }) ?? -1,
                               TaskParse.priNames.firstIndex(where: { TaskKit.eq($0, names[b]) }) ?? -1)
            }
        } else {
            order = TaskKit.stable(order) { (a: Int, b: Int) -> Int in
                let ea = names[a].isEmpty ? 1 : 0
                let eb = names[b].isEmpty ? 1 : 0
                return ea != eb ? ea - eb : TaskKit.cmp(names[a], names[b])
            }
        }
        if q.groupReverse { order = order.reversed() }
        return order.map { (names[$0], lists[$0]) }
    }
}

/// Rapoarte de sarcini: agendă, interogări, tablă pe zile, planul zilei.
enum TaskView {
    static func glyph(_ t: TaskX) -> String {
        switch t.status {
        case "x", "X": return "☑"
        case "/": return "◐"
        case "-": return "☒"
        case ">": return "▷"
        case "<": return "◁"
        default: return "☐"
        }
    }

    static func badges(_ t: TaskX) -> String {
        var b: [String] = []
        if let d = t.due { b.append("📅 " + d) }
        if let d = t.scheduled { b.append("⏳ " + d) }
        if let d = t.start { b.append("🛫 " + d) }
        if t.pri != 3 { b.append(TaskParse.priEmoji[t.pri]) }
        if let r = t.recur { b.append("🔁 " + r) }
        return b.joined(separator: " ")
    }

    /// `re` = comanda care reface raportul după o bifare.
    static func item(_ t: TaskX, _ re: Act?) -> RItem {
        var args: [String: String] = [:]
        args["path"] = t.path
        args["line"] = String(t.line)
        args["text"] = t.raw
        if let r = re {
            args["re"] = r.cmd
            for (k, v) in r.args { args["re." + k] = v }
        }
        let b = badges(t)
        return RItem(text: glyph(t) + " " + t.desc, path: t.path, sub: Md.baseName(t.path) + (b.isEmpty ? "" : " · " + b), act: Act(cmd: "act_task_toggle", args: args))
    }

    static func list(_ ts: [TaskX], _ re: Act?) -> RB { .l(ts.map { item($0, re) }) }

    static func query(_ v: Vault, _ src: String, _ today: String, _ re: Act?) throws -> VReport {
        let q = try TaskQuery.parse(src, today)
        if let e = q.error { return VReport(title: "@c_tasks_query", blocks: [.h("@m_bad_filter"), .mono(e)]) }
        let groups = TaskQuery.run(v, q, today)
        var blocks: [RB] = []
        var total = 0
        for (name, ts) in groups {
            if !name.isEmpty { blocks.append(.h(name)) }
            blocks.append(list(ts, re))
            total += ts.count
        }
        if total == 0 { blocks.append(.h("@t_no_tasks")) }
        return VReport(title: "@c_tasks_query", blocks: blocks)
    }

    /// Agenda: întârziate, azi, mâine, următoarele 7 zile, mai târziu, fără dată. Doar sarcinile deschise.
    static func buckets(_ v: Vault, _ today: String) -> [(String, [TaskX])] {
        let open = TaskParse.all(v).filter { $0.isOpen }
        let tomorrow = DateX.addDays(today, 1)
        let week = DateX.addDays(today, 7)
        func by(_ f: (String?) -> Bool) -> [TaskX] {
            TaskKit.stable(open.filter { f($0.date) }) { (a: TaskX, b: TaskX) -> Int in
                var c = TaskKit.cmp(a.date ?? "", b.date ?? "")
                if c != 0 { return c }
                c = TaskKit.cmpInt(a.pri, b.pri)
                if c != 0 { return c }
                return TaskKit.cmp(a.path, b.path)
            }
        }
        return [
            ("@t_overdue", by { $0 != nil && TaskKit.cmp($0 ?? "", today) < 0 }),
            ("@t_today", by { $0 != nil && TaskKit.eq($0 ?? "", today) }),
            ("@t_tomorrow", by { $0 != nil && TaskKit.eq($0 ?? "", tomorrow) }),
            ("@t_next7", by { $0 != nil && TaskKit.cmp($0 ?? "", tomorrow) > 0 && TaskKit.cmp($0 ?? "", week) <= 0 }),
            ("@t_later", by { $0 != nil && TaskKit.cmp($0 ?? "", week) > 0 }),
            ("@t_undated", by { $0 == nil }),
        ]
    }

    static func agenda(_ v: Vault, _ today: String, onlyDated: Bool = false) -> VReport {
        let re = Act(cmd: "agenda")
        var blocks: [RB] = []
        var total = 0
        for (name, ts) in buckets(v, today) {
            if ts.isEmpty || (onlyDated && name == "@t_undated") { continue }
            blocks.append(.h(name))
            blocks.append(list(ts, re))
            total += ts.count
        }
        if total == 0 { blocks.append(.h("@t_no_tasks")) }
        return VReport(title: "@c_agenda", blocks: blocks)
    }

    static func board(_ v: Vault, _ today: String) -> VReport {
        let re = Act(cmd: "agenda_board")
        let cols = buckets(v, today).filter { $0.0 != "@t_undated" || !$0.1.isEmpty }
        return VReport(title: "@c_agenda_board", blocks: [.board(cols.map { ($0.0, $0.1.map { item($0, re) }) })])
    }
}

/// Planul zilei: sarcini cu ore (`09:00 - 10:30 text`), ordonate.
enum DayPlan {
    private static let S = TaskKit.S
    private static let D = TaskKit.D
    private static let DOT = TaskKit.DOT

    private static let timeRe = Rx(#"^(\#(D){1,2}):(\#(D){2})(?:\#(S)*[-–]\#(S)*(\#(D){1,2}):(\#(D){2}))?\#(S)+(\#(DOT)*)$"#)
    private static let shiftRe = Rx(#"^(\#(S)*(?:[-*+]|\#(D)+[.)])\#(S)+\[\#(DOT)\]\#(S)+)(\#(D){1,2}):(\#(D){2})(?:(\#(S)*[-–]\#(S)*)(\#(D){1,2}):(\#(D){2}))?(\#(DOT)*)$"#)

    static func minutes(_ h: String, _ m: String) -> Int { (TaskKit.toIntOrNull(h) ?? 0) * 60 + (TaskKit.toIntOrNull(m) ?? 0) }

    static func fmt(_ min: Int) -> String {
        let x = ((min % 1440) + 1440) % 1440
        return DateX.pad(x / 60, 2) + ":" + DateX.pad(x % 60, 2)
    }

    /// (început, sfârșit sau -1, text) dacă descrierea începe cu o oră.
    static func parse(_ desc: String) -> (Int, Int, String)? {
        guard let m = timeRe.entire(TaskKit.trim(desc)) else { return nil }
        let a = minutes(m[1], m[2])
        let b = m[3].isEmpty ? -1 : minutes(m[3], m[4])
        if a >= 1440 || b >= 1440 * 2 { return nil }
        return (a, b, m[5])
    }

    static func view(_ v: Vault, _ date: String) -> VReport {
        let p = v.dailyPath(date)
        var seen = Set<TaskKit.K16>()
        var ts: [TaskX] = []
        for t in TaskParse.all(v) where TaskKit.eq(t.path, p) || t.due.map({ TaskKit.eq($0, date) }) == true || t.scheduled.map({ TaskKit.eq($0, date) }) == true {
            if seen.insert(TaskKit.K16(t.path + ":" + String(t.line))).inserted { ts.append(t) }
        }
        var timed: [((Int, Int, String), TaskX)] = []
        var loose: [TaskX] = []
        for t in ts {
            if let x = parse(t.desc) { timed.append((x, t)) } else { loose.append(t) }
        }
        timed = TaskKit.stable(timed) { (a: ((Int, Int, String), TaskX), b: ((Int, Int, String), TaskX)) -> Int in TaskKit.cmpInt(a.0.0, b.0.0) }
        let re = Act(cmd: "plan_view", args: ["when": date])
        var blocks: [RB] = []
        blocks.append(.h(date))
        var items: [RItem] = []
        for (x, t) in timed {
            let span = fmt(x.0) + (x.1 >= 0 ? "–" + fmt(x.1) : "")
            let it = TaskView.item(t, re)
            items.append(RItem(text: TaskView.glyph(t) + " " + span + "  " + x.2, path: it.path, sub: it.sub, act: it.act))
        }
        blocks.append(.l(items))
        if !loose.isEmpty { blocks.append(.h("@t_undated")); blocks.append(TaskView.list(loose, re)) }
        if ts.isEmpty { blocks.append(.h("@t_no_tasks")) }
        return VReport(title: "@c_plan_view", blocks: blocks)
    }

    /// Mută ora `HH:MM` de la începutul sarcinii din `line` cu `delta` minute.
    static func shift(_ line: String, _ delta: Int) -> String {
        guard let m = shiftRe.entire(line) else { return line }
        let a = fmt(TaskKit.add32(minutes(m[2], m[3]), delta))
        let b = m[5].isEmpty ? "" : m[4] + fmt(TaskKit.add32(minutes(m[5], m[6]), delta))
        return m[1] + a + b + m[7]
    }
}
