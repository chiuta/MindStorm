import Foundation

// Ajutoare pentru portul analizei (Analysis.kt, CmdAnalysis.kt): oglindesc semantica Kotlin/Java acolo unde Swift diferă —
// ordinea șirurilor pe unități UTF-16, Math.round, Double.toString, take(n), spațiile albe, literele, sortarea stabilă.

/// Excepția pe care Kotlin ar fi aruncat-o și pe care `Commands.run` o prinde (aici: `take(n)` cu n negativ); comenzile o întorc ca `Out.fail(mesaj)`.
struct KException: Error { var message: String }

enum KA {
    /// `String.compareTo` din Kotlin: ordine lexicografică pe unități UTF-16 (`<` din Swift compară scalari Unicode normalizați).
    static func cmp(_ a: String, _ b: String) -> Int {
        var i = a.utf16.makeIterator()
        var j = b.utf16.makeIterator()
        while true {
            let x = i.next(), y = j.next()
            if x == nil && y == nil { return 0 }
            guard let p = x else { return -1 }
            guard let q = y else { return 1 }
            if p != q { return p < q ? -1 : 1 }
        }
    }

    /// Compară doi întregi: -1, 0 sau 1.
    static func ci(_ a: Int, _ b: Int) -> Int { a < b ? -1 : (a > b ? 1 : 0) }

    /// `sortedWith` din Kotlin: sortare stabilă; la egalitate rămâne ordinea inițială (sort-ul din Swift nu e garantat stabil).
    static func sorted<T>(_ a: [T], _ c: (T, T) -> Int) -> [T] {
        a.enumerated().sorted { x, y in
            let r = c(x.element, y.element)
            return r != 0 ? r < 0 : x.offset < y.offset
        }.map { $0.element }
    }

    /// `take(n)` din Kotlin: aruncă `IllegalArgumentException` pentru n negativ (chiar și pe o listă goală).
    static func take<T>(_ a: [T], _ n: Int) throws -> [T] {
        if n < 0 { throw KException(message: "Requested element count \(n) is less than zero.") }
        return Array(a.prefix(n))
    }

    /// `String.take(n)` din Kotlin (n ≥ 0): primele n unități UTF-16; o pereche surogat tăiată devine U+FFFD.
    static func takeStr(_ s: String, _ n: Int) -> String {
        s.utf16.count <= n ? s : String(decoding: Array(s.utf16.prefix(n)), as: UTF16.self)
    }

    /// `Math.round(double)`: jumătățile se rotunjesc în sus, NaN dă 0, rezultatul e limitat la intervalul Long.
    static func mathRound(_ x: Double) -> Int {
        if x.isNaN { return 0 }
        if x >= 9.2233720368547758e18 { return Int.max }
        if x <= -9.2233720368547758e18 { return Int.min }
        let f = x.rounded(.down)
        return Int(x - f >= 0.5 ? f + 1 : f)
    }

    /// `Double.toInt()`: trunchiere, NaN dă 0, limitat la intervalul Int pe 32 de biți.
    static func toInt(_ d: Double) -> Int {
        if d.isNaN { return 0 }
        if d >= 2147483647 { return 2147483647 }
        if d <= -2147483648 { return -2147483648 }
        return Int(d)
    }

    /// `Double.toString()` din Java/Kotlin: „12.5”, „100.0”, „1.0E7”, „1.2E-5”, „NaN”, „Infinity”.
    static func dstr(_ d: Double) -> String {
        if d.isNaN { return "NaN" }
        if d.isInfinite { return d < 0 ? "-Infinity" : "Infinity" }
        if d == 0 { return d.sign == .minus ? "-0.0" : "0.0" }
        var s = "\(d.magnitude)"
        var exp = 0
        if let e = s.firstIndex(where: { $0 == "e" || $0 == "E" }) {
            exp = Int(s[s.index(after: e)...].replacingOccurrences(of: "+", with: "")) ?? 0
            s = String(s[..<e])
        }
        let parts = s.split(separator: ".", omittingEmptySubsequences: false).map { String($0) }
        let ip = parts[0]
        let fp = parts.count > 1 ? parts[1] : ""
        var digits = Array(ip + fp)
        var point = ip.count + exp
        while digits.count > 1 && digits[0] == "0" { digits.removeFirst(); point -= 1 }
        while digits.count > 1 && digits[digits.count - 1] == "0" { digits.removeLast() }
        let ds = String(digits)
        let e10 = point - 1
        var r: String
        if e10 >= -3 && e10 < 7 {
            if point <= 0 { r = "0." + String(repeating: "0", count: -point) + ds }
            else if point >= ds.count { r = ds + String(repeating: "0", count: point - ds.count) + ".0" }
            else { r = String(ds.prefix(point)) + "." + String(ds.dropFirst(point)) }
        } else {
            r = String(ds.prefix(1)) + "." + (ds.count > 1 ? String(ds.dropFirst()) : "0") + "E" + String(e10)
        }
        return d < 0 ? "-" + r : r
    }

    /// `toString()` al unei valori de proprietate din Kotlin: număr → „10.0”, listă → „[a, b]”.
    static func kstr(_ v: PV) -> String {
        switch v {
        case .s(let x): return x
        case .b(let x): return x ? "true" : "false"
        case .n(let x): return dstr(x)
        case .l(let a): return "[" + a.map { kstr($0) }.joined(separator: ", ") + "]"
        }
    }

    /// `Char.isWhitespace()` din Kotlin pe o unitate UTF-16 (JVM: `Character.isWhitespace || isSpaceChar`).
    static func isWs(_ u: UInt16) -> Bool {
        switch u {
        case 0x09...0x0D, 0x1C...0x20, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000: return true
        default: return false
        }
    }

    /// `Char.isLetter()` din Kotlin pe o unitate UTF-16: litere din planul de bază; o jumătate de pereche surogat nu e literă.
    static func isLetterUnit(_ u: UInt16) -> Bool {
        guard let s = Unicode.Scalar(u) else { return false }
        switch s.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter: return true
        default: return false
        }
    }

    /// `String.trim()` din Kotlin.
    static func trim(_ s: String) -> String {
        let u = Array(s.utf16)
        var a = 0, b = u.count
        while a < b && isWs(u[a]) { a += 1 }
        while b > a && isWs(u[b - 1]) { b -= 1 }
        return a == 0 && b == u.count ? s : String(decoding: u[a..<b], as: UTF16.self)
    }

    /// `String.trimEnd()` din Kotlin.
    static func trimEnd(_ s: String) -> String {
        let u = Array(s.utf16)
        var b = u.count
        while b > 0 && isWs(u[b - 1]) { b -= 1 }
        return b == u.count ? s : String(decoding: u[0..<b], as: UTF16.self)
    }

    /// `String.isBlank()` din Kotlin.
    static func blank(_ s: String) -> Bool { s.utf16.allSatisfy { isWs($0) } }

    /// `String.contains(sub)` din Kotlin: căutare literală pe unități UTF-16 (nu pe caractere Swift).
    static func has(_ s: String, _ sub: String) -> Bool { s.range(of: sub, options: .literal) != nil }
}
