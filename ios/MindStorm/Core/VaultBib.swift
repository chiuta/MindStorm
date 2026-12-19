import Foundation

// Portul Swift al Bib.kt (1/3): intrări BibTeX, citirea fișierelor .bib, curățarea LaTeX, persoane.
// Ca în Kotlin, textul .bib se parcurge pe unități UTF-16.

private func jrx(_ p: String) -> TaskKit.Rx { TaskKit.Rx(TaskKit.icu(p)) }

private let uLB: UInt16 = 123, uRB: UInt16 = 125, uLP: UInt16 = 40, uRP: UInt16 = 41, uBS: UInt16 = 92
private let uDQ: UInt16 = 34, uEQ: UInt16 = 61, uCOMMA: UInt16 = 44, uHASH: UInt16 = 35, uAT: UInt16 = 64

private func isLetterU(_ u: UInt16) -> Bool {
    guard let sc = Unicode.Scalar(UInt32(u)) else { return false }
    switch sc.properties.generalCategory {
    case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter: return true
    default: return false
    }
}

private func isDigitU(_ u: UInt16) -> Bool { Unicode.Scalar(UInt32(u))?.properties.generalCategory == .decimalNumber }

struct BibEntry {
    var type: String
    var key: String
    /// Câmpurile, în ordinea în care au fost citite (ca un LinkedHashMap: o cheie repetată își schimbă doar valoarea).
    private(set) var fields: [(String, String)]

    init(type: String, key: String, fields: [(String, String)]) {
        self.type = type
        self.key = key
        var out: [(String, String)] = []
        for (k, v) in fields {
            if let i = out.firstIndex(where: { $0.0 == k }) { out[i].1 = v } else { out.append((k, v)) }
        }
        self.fields = out
    }

    func f(_ k: String) -> String { fields.first(where: { $0.0 == k })?.1 ?? "" }
    var fieldKeys: [String] { fields.map { $0.0 } }
}

struct Person: Equatable { var last: String; var first: String }

/// Sursele din vault: cheie → (cale, intrare), în ordinea inserării (ca LinkedHashMap).
struct BibSources {
    private(set) var keys: [String] = []
    private var m: [String: (String, BibEntry)] = [:]

    subscript(k: String) -> (String, BibEntry)? { m[k] }
    func containsKey(_ k: String) -> Bool { m[k] != nil }
    var values: [(String, BibEntry)] { keys.compactMap { m[$0] } }
    var count: Int { keys.count }
    var isEmpty: Bool { keys.isEmpty }

    mutating func add(_ key: String, _ path: String, _ e: BibEntry) {
        if m[key] == nil { keys.append(key) }
        m[key] = (path, e)
    }
}

/// Bibliografie: citire BibTeX, note-sursă cu proprietăți, citări `[@cheie]` (sintaxa Pandoc) și stiluri APA, MLA, Chicago, IEEE (aproximative).
enum Bib {
    static let styles: [String] = ["apa", "mla", "chicago", "ieee"]

    // ---- BibTeX ----

    static func parse(_ src: String) -> [BibEntry] {
        let s: [UInt16] = Array(src.utf16)
        let n = s.count
        var out: [BibEntry] = []
        var macros: [String: String] = [:]
        var i = 0
        func str(_ a: Int, _ b: Int) -> String { String(decoding: s[a..<b], as: UTF16.self) }
        func ws(_ u: UInt16) -> Bool { TaskKit.isWS(UInt32(u)) }
        func skipWs() { while i < n && ws(s[i]) { i += 1 } }
        // i la deschidere; întoarce interiorul și trece de închidere
        func balanced(_ open: UInt16, _ close: UInt16) -> String {
            var d = 0
            let st = i + 1
            while i < n {
                if s[i] == uBS && i + 1 < n { i += 2; continue }
                if s[i] == open { d += 1 }
                if s[i] == close {
                    d -= 1
                    if d == 0 { let r = str(min(st, n), i); i += 1; return r }
                }
                i += 1
            }
            return str(min(st, n), n)
        }
        func value() -> String {
            var sb = ""
            while i < n {
                skipWs()
                if i >= n { break }
                if s[i] == uLB {
                    sb += balanced(uLB, uRB)
                } else if s[i] == uDQ {
                    var d = 0
                    i += 1
                    let st = i
                    while i < n && !(s[i] == uDQ && d == 0) {
                        if s[i] == uLB { d += 1 }
                        if s[i] == uRB { d -= 1 }
                        i += 1
                    }
                    sb += str(st, min(i, n))
                    i += 1
                } else {
                    let st = i
                    while i < n && s[i] != uCOMMA && s[i] != uRB && s[i] != uRP && s[i] != uHASH && !ws(s[i]) { i += 1 }
                    let tok = str(st, i)
                    if tok.utf16.allSatisfy({ isDigitU($0) }) { sb += tok } else { sb += macros[TaskKit.lower(tok)] ?? tok }
                }
                skipWs()
                if i < n && s[i] == uHASH { i += 1 } else { break }
            }
            return sb
        }
        while i < n {
            guard let at = s[i...].firstIndex(of: uAT) else { break }
            i = at + 1
            let ts = i
            while i < n && isLetterU(s[i]) { i += 1 }
            let type = TaskKit.lower(str(ts, i))
            skipWs()
            if i >= n || (s[i] != uLB && s[i] != uLP) { continue }
            let close: UInt16 = s[i] == uLB ? uRB : uRP
            let open = s[i]
            if type == "comment" || type == "preamble" { _ = balanced(open, close); continue }
            i += 1
            if type == "string" {
                skipWs()
                let ks = i
                while i < n && s[i] != uEQ && s[i] != close { i += 1 }
                let name = TaskKit.lower(TaskKit.trim(str(ks, i)))
                if i < n && s[i] == uEQ { i += 1; macros[name] = value() }
                while i < n && s[i] != close { i += 1 }
                i += 1
                continue
            }
            skipWs()
            let ks = i
            while i < n && s[i] != uCOMMA && s[i] != close { i += 1 }
            let key = TaskKit.trim(str(ks, i))
            var fields: [(String, String)] = []
            while i < n && s[i] != close {
                if s[i] == uCOMMA || ws(s[i]) { i += 1; continue }
                let fs = i
                while i < n && s[i] != uEQ && s[i] != uCOMMA && s[i] != close { i += 1 }
                let name = TaskKit.lower(TaskKit.trim(str(fs, i)))
                if i < n && s[i] == uEQ {
                    i += 1
                    let v = value()
                    if !name.isEmpty { fields.append((name, TaskKit.trim(v))) }
                }
            }
            i += 1
            if !key.isEmpty { out.append(BibEntry(type: type, key: key, fields: fields)) }
        }
        return out
    }

    // ---- LaTeX → text simplu ----

    private static let accents: [String: String] = ["'": "\u{0301}", "`": "\u{0300}", "^": "\u{0302}", "\"": "\u{0308}", "~": "\u{0303}",
        "c": "\u{0327}", "v": "\u{030C}", "r": "\u{030A}", "=": "\u{0304}", ".": "\u{0307}", "u": "\u{0306}", "H": "\u{030B}"]
    private static let accentRe = jrx(#"\\(['`^"~=.cvruH])\s*(?:\{\s*(\\i|\\j|[A-Za-z])\s*\}|(\\i|\\j|[A-Za-z]))"#)
    private static let specials: [(String, String)] = [("\\ss", "ß"), ("\\ae", "æ"), ("\\AE", "Æ"), ("\\oe", "œ"), ("\\OE", "Œ"), ("\\aa", "å"),
        ("\\AA", "Å"), ("\\o", "ø"), ("\\O", "Ø"), ("\\l", "ł"), ("\\L", "Ł"), ("\\&", "&"), ("\\%", "%"), ("\\$", "$"), ("\\_", "_"), ("\\#", "#")]
    private static let specialRes: [(TaskKit.Rx, String)] = specials.map { (a: (String, String)) -> (TaskKit.Rx, String) in
        (TaskKit.Rx(NSRegularExpression.escapedPattern(for: a.0) + "(?![A-Za-z])"), a.1)
    }
    private static let cmdRe = jrx(#"\\[A-Za-z]+\*?\s*"#)
    static let spacesRe = jrx(#"\s+"#)

    /// Text LaTeX → text simplu: accente, litere speciale, `--`, ghilimele, acolade.
    static func clean(_ s: String) -> String {
        var t = accentRe.replace(s) { (h: TaskKit.Hit) -> String in
            let b: String = (h.g[2].isEmpty ? h.g[3] : h.g[2]).removingPrefix("\\")
            return b + (accents[h.g[1]] ?? "")
        }
        for (rx, b) in specialRes { t = rx.replace(t, with: b) }
        t = KU.lit(KU.lit(KU.lit(KU.lit(KU.lit(t, "---", "—"), "--", "–"), "``", "“"), "''", "”"), "~", " ")
        t = cmdRe.replace(t, with: "")
        t = KU.lit(KU.lit(KU.lit(t, "{", ""), "}", ""), "\\", "")
        return TaskKit.trim(spacesRe.replace(t.precomposedStringWithCanonicalMapping, with: " "))
    }

    // ---- persoane ----

    private static func splitTop(_ s: [UInt16], _ sep: ([UInt16], Int) -> Int) -> [String] {
        var out: [String] = []
        var d = 0
        var st = 0
        var i = 0
        while i < s.count {
            let c = s[i]
            if c == uLB { d += 1 } else if c == uRB { d -= 1 }
            let len = d == 0 ? sep(s, i) : 0
            if len > 0 { out.append(String(decoding: s[st..<i], as: UTF16.self)); i += len; st = i; continue }
            i += 1
        }
        out.append(String(decoding: s[min(st, s.count)...], as: UTF16.self))
        return out
    }

    private static func andSep(_ t: [UInt16], _ i: Int) -> Int {
        if i + 5 > t.count { return 0 }
        return TaskKit.eqIC(String(decoding: t[i..<(i + 5)], as: UTF16.self), " and ") ? 5 : 0
    }

    static func people(_ s: String) -> [Person] {
        splitTop(Array(s.utf16), andSep).map { TaskKit.trim($0) }.filter { !$0.isEmpty }.map { person($0) }
    }

    private static func firstIsLower(_ w: String) -> Bool {
        guard let u = w.utf16.first, let sc = Unicode.Scalar(UInt32(u)) else { return false }
        return sc.properties.isLowercase
    }

    private static func person(_ raw: String) -> Person {
        let u = Array(raw.utf16)
        let parts: [String] = splitTop(u) { (t: [UInt16], i: Int) -> Int in t[i] == uCOMMA ? 1 : 0 }.map { TaskKit.trim($0) }
        if parts.count >= 2 { return Person(last: clean(parts[0]), first: clean(parts[parts.count - 1])) }
        let words: [String] = splitTop(u) { (t: [UInt16], i: Int) -> Int in TaskKit.isWS(UInt32(t[i])) ? 1 : 0 }.filter { !TaskKit.isBlank($0) }
        if words.isEmpty { return Person(last: "", first: "") }
        if words.count == 1 { return Person(last: clean(words[0]), first: "") }
        var k = words.count - 1
        while k > 1 && firstIsLower(words[k - 1]) { k -= 1 }
        return Person(last: clean(words[k...].joined(separator: " ")), first: clean(words[0..<k].joined(separator: " ")))
    }

    static func initials(_ first: String, _ dots: Bool = true) -> String {
        var out: [String] = []
        for w in spacesRe.split(first) where !w.isEmpty {
            var parts: [String] = []
            for p in w.components(separatedBy: "-") where !p.isEmpty {
                let c = String(decoding: [p.utf16[p.utf16.startIndex]], as: UTF16.self).uppercased()
                parts.append(c + (dots ? "." : ""))
            }
            out.append(parts.joined(separator: "-"))
        }
        return out.joined(separator: " ")
    }

    static func names(_ e: BibEntry, _ key: String = "author") -> [Person] { people(e.f(key)) }
}
