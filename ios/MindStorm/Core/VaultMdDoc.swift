import Foundation

// Portul Swift al MdDoc.kt (partea 1): tipurile arborelui Markdown (MB, LItem, MI) și ajutoarele de text în stil Kotlin.
// Indicii din analiza în linie sunt unități UTF-16, ca în Kotlin (nu apar în afara acestor fișiere).

/// Bloc Markdown (arbore) — baza comună a exporturilor: HTML, prezentare, DOCX, EPUB, LaTeX, text simplu, OPML.
enum MB {
    case h(level: Int, inl: [MI])
    case p(inl: [MI])
    case li(items: [LItem], ordered: Bool, start: Int = 1)
    case q(blocks: [MB], callout: String? = nil, title: [MI] = [], fold: String = "")
    case code(lang: String, text: String)
    case tbl(head: [[MI]], rows: [[[MI]]], align: [Character])
    case math(tex: String)
    case fn(id: String, inl: [MI])
    case hr
}

/// Element de listă: `task` e caracterul din `[ ]` (sau nil), `blocks` conținutul (primul e de obicei un paragraf).
struct LItem {
    var task: Character?
    var blocks: [MB]
    init(_ task: Character?, _ blocks: [MB]) { self.task = task; self.blocks = blocks }
}

/// Conținut în linie.
enum MI {
    case t(s: String)
    case strong(k: [MI])
    case em(k: [MI])
    case del(k: [MI])
    case mark(k: [MI])
    case code(s: String)
    case link(k: [MI], url: String)
    case wiki(target: String, label: String, embed: Bool, anchor: String = "")
    case img(alt: String, url: String)
    case tag(s: String)
    case math(tex: String)
    case fnRef(id: String)
    case br
}

/// Ajutoare care oglindesc semantica Kotlin (String = unități UTF-16, `isWhitespace`, `split`, `trim`).
enum MDK {
    /// `Char.isWhitespace()` din Kotlin: Character.isWhitespace || Character.isSpaceChar.
    static func isWs(_ u: UInt16) -> Bool {
        if u == 32 || (u >= 9 && u <= 13) || (u >= 28 && u <= 31) { return true }
        if u < 128 { return false }
        guard let s = Unicode.Scalar(u) else { return false }
        switch s.properties.generalCategory {
        case .spaceSeparator, .lineSeparator, .paragraphSeparator: return true
        default: return false
        }
    }

    /// `Char.isLetterOrDigit()` din Kotlin pe o unitate UTF-16 (surogatele nu sunt litere).
    static func isLetterOrDigit(_ u: UInt16) -> Bool {
        guard let s = Unicode.Scalar(u) else { return false }
        switch s.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .decimalNumber: return true
        default: return false
        }
    }

    static func isWord(_ u: UInt16) -> Bool { u == 0x5F || isLetterOrDigit(u) }

    static func u(_ s: String) -> [UInt16] { Array(s.utf16) }
    static func str<C: Collection>(_ a: C) -> String where C.Element == UInt16 { String(decoding: a, as: UTF16.self) }

    /// `substring(i, j)` tolerant (indicii se limitează la șir).
    static func sub(_ a: [UInt16], _ i: Int, _ j: Int) -> String {
        let x = max(0, min(i, a.count))
        let y = max(x, min(j, a.count))
        return str(a[x..<y])
    }

    static func starts(_ a: [UInt16], _ p: [UInt16], _ at: Int) -> Bool {
        if at < 0 || at + p.count > a.count { return false }
        var k = 0
        while k < p.count { if a[at + k] != p[k] { return false }; k += 1 }
        return true
    }

    static func indexOf(_ a: [UInt16], _ p: [UInt16], _ from: Int = 0) -> Int {
        var i = max(0, from)
        if p.isEmpty { return min(i, a.count) }
        while i + p.count <= a.count {
            if a[i] == p[0] && starts(a, p, i) { return i }
            i += 1
        }
        return -1
    }

    /// `lastIndexOf(p, from)`: ultima apariție care începe la cel mult `from`.
    static func lastIndexOf(_ a: [UInt16], _ p: [UInt16], _ from: Int) -> Int {
        var i = min(from, a.count - p.count)
        while i >= 0 { if starts(a, p, i) { return i }; i -= 1 }
        return -1
    }

    static func sw(_ s: String, _ p: String) -> Bool { s.utf16.starts(with: p.utf16) }
    static func ew(_ s: String, _ p: String) -> Bool { s.utf16.reversed().starts(with: p.utf16.reversed()) }

    static func isBlank(_ s: String) -> Bool { s.utf16.allSatisfy { isWs($0) } }

    static func trimStart(_ s: String) -> String {
        let a = u(s)
        var k = 0
        while k < a.count && isWs(a[k]) { k += 1 }
        return k == 0 ? s : str(a[k...])
    }

    static func trimEnd(_ s: String) -> String {
        let a = u(s)
        var k = a.count
        while k > 0 && isWs(a[k - 1]) { k -= 1 }
        return k == a.count ? s : str(a[0..<k])
    }

    static func trim(_ s: String) -> String { trimStart(trimEnd(s)) }

    /// `trimStart(c1, c2…)` / `trimEnd(…)` / `trim(…)` cu un set de caractere (ASCII).
    static func trimSet(_ s: String, _ cs: String, start: Bool = true, end: Bool = true) -> String {
        let set = Array(cs.utf16)
        let a = u(s)
        var i = 0
        var j = a.count
        if start { while i < j && set.contains(a[i]) { i += 1 } }
        if end { while j > i && set.contains(a[j - 1]) { j -= 1 } }
        return (i == 0 && j == a.count) ? s : str(a[i..<j])
    }

    /// `split("\n")` din Kotlin: fiecare „\n” taie (și după „\r”), șirurile goale de la sfârșit se păstrează.
    static func split(_ s: String) -> [String] {
        var out: [String] = []
        var cur: [UInt16] = []
        for x in s.utf16 {
            if x == 10 { out.append(str(cur)); cur.removeAll(keepingCapacity: true) } else { cur.append(x) }
        }
        out.append(str(cur))
        return out
    }

    /// `replace("\r\n", "\n")`.
    static func crlf(_ s: String) -> String {
        if !s.utf16.contains(13) { return s }
        let a = u(s)
        var out: [UInt16] = []
        out.reserveCapacity(a.count)
        var i = 0
        while i < a.count {
            if a[i] == 13 && i + 1 < a.count && a[i + 1] == 10 { i += 1; continue }
            out.append(a[i])
            i += 1
        }
        return str(out)
    }

    /// Prima linie după frontmatter (0 dacă nu există), ca `Md.frontmatter(...).second`.
    static func bodyStart(_ lines: [String]) -> Int {
        if lines.isEmpty || trim(lines[0]) != "---" { return 0 }
        var i = 1
        while i < lines.count {
            let t = trim(lines[i])
            if t == "---" || t == "..." { return i + 1 }
            i += 1
        }
        return 0
    }

    /// `Md.body(text)`: textul fără frontmatter (liniile se taie doar la „\n”).
    static func body(_ text: String) -> String {
        let ls = split(text)
        return ls.dropFirst(bodyStart(ls)).joined(separator: "\n")
    }

    /// `substringAfterLast(c, "")` și `substringBeforeLast(c)`.
    static func afterLast(_ s: String, _ c: UInt16, _ def: String = "") -> String {
        let a = u(s)
        guard let k = a.lastIndex(of: c) else { return def }
        return str(a[(k + 1)...])
    }

    static func beforeLast(_ s: String, _ c: UInt16) -> String {
        let a = u(s)
        guard let k = a.lastIndex(of: c) else { return s }
        return str(a[0..<k])
    }

    /// `replaceFirstChar { it.uppercase() }`.
    static func capitalized(_ s: String) -> String {
        guard let f = s.first else { return s }
        return String(f).uppercased() + String(s.dropFirst())
    }
}
