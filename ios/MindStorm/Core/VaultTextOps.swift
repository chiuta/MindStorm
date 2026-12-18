import Foundation

// Portul Swift al TextOps.kt (obiectele TextOps și Snip): sortare, litere mari/mici, reflow, ghilimele tipografice, linter, fragmente.
// Lățimile (reflow) se măsoară în unități UTF-16 ca în Kotlin; pozițiile întoarse (Ed) sunt în caractere.

extension KU {
    /// Kotlin `Char.isLetter()`: categoriile Unicode L*.
    static func isLetter(_ c: Character) -> Bool {
        guard let u = c.unicodeScalars.first else { return false }
        switch u.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter: return true
        default: return false
        }
    }

    static func isDigit(_ c: Character) -> Bool { c.unicodeScalars.first?.properties.generalCategory == .decimalNumber }
    static func isLetterOrDigit(_ c: Character) -> Bool { isLetter(c) || isDigit(c) }

    static func trimStartWS(_ s: String) -> String {
        var a = Array(s)
        var k = 0
        while k < a.count && a[k].isWhitespace { k += 1 }
        a.removeFirst(k)
        return String(a)
    }

    private static func cased(_ c: Character) -> Bool { c.unicodeScalars.first?.properties.isCased ?? false }
    private static func ignorable(_ c: Character) -> Bool { c.unicodeScalars.first?.properties.isCaseIgnorable ?? false }

    private static func finalSigma(_ cs: [Character], _ i: Int) -> Bool {
        var k = i - 1
        while k >= 0 && ignorable(cs[k]) { k -= 1 }
        if k < 0 || !cased(cs[k]) { return false }
        var j = i + 1
        while j < cs.count && ignorable(cs[j]) { j += 1 }
        return !(j < cs.count && cased(cs[j]))
    }

    /// Kotlin `lowercase()` (Locale.ROOT): ca `lowercased()`, plus sigma final (Σ → ς) ca în Java.
    static func lower(_ s: String) -> String {
        if !s.contains("Σ") { return s.lowercased() }
        let cs = Array(s)
        var out = ""
        var i = 0
        while i < cs.count {
            if cs[i] == "Σ" && finalSigma(cs, i) { out += "ς" } else { out += String(cs[i]).lowercased() }
            i += 1
        }
        return out
    }

    /// Kotlin `Char.uppercaseChar()`: doar corespondența simplă (ß rămâne ß).
    static func upperChar(_ c: Character) -> Character {
        let u = String(c).uppercased()
        return u.count == 1 ? Character(u) : c
    }
}

/// Unelte pe linii și text: sortare, litere mari/mici, reflow, ghilimele tipografice, linter.
enum TextOps {
    // ---- ordinea „naturală” (pe unități UTF-16, ca String.compareTo din Kotlin) ----

    private static func chunks(_ s: [UInt16]) -> [[UInt16]] {
        var out: [[UInt16]] = []
        var cur: [UInt16] = []
        var dig = false
        var first = true
        for ch in s {
            let d: Bool = ch >= 48 && ch <= 57
            if !first && d != dig { out.append(cur); cur = [] }
            dig = d
            first = false
            cur.append(ch)
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }

    private static func cmpUnits(_ a: [UInt16], _ b: [UInt16]) -> Int {
        let n = min(a.count, b.count)
        var i = 0
        while i < n {
            if a[i] != b[i] { return a[i] < b[i] ? -1 : 1 }
            i += 1
        }
        return a.count == b.count ? 0 : (a.count < b.count ? -1 : 1)
    }

    private static func numCmp(_ p: [UInt16], _ q: [UInt16]) -> Int {
        var x = p[...]
        while let f = x.first, f == 48 { x = x.dropFirst() }
        var y = q[...]
        while let f = y.first, f == 48 { y = y.dropFirst() }
        if x.count != y.count { return x.count < y.count ? -1 : 1 }
        return cmpUnits(Array(x), Array(y))
    }

    static func natKey(_ s: String) -> [[UInt16]] { chunks(Array(KU.lower(s).utf16)) }

    static func cmpKeys(_ a: [[UInt16]], _ b: [[UInt16]]) -> Int {
        let n = min(a.count, b.count)
        var i = 0
        while i < n {
            let p = a[i], q = b[i]
            let pn: Bool = p[0] >= 48 && p[0] <= 57
            let qn: Bool = q[0] >= 48 && q[0] <= 57
            let c: Int = (pn && qn) ? numCmp(p, q) : cmpUnits(p, q)
            if c != 0 { return c }
            i += 1
        }
        return a.count == b.count ? 0 : (a.count < b.count ? -1 : 1)
    }

    /// Ordine „naturală”: fără diferență între litere mari/mici, numerele după valoare (2 < 10).
    static func natCmp(_ x: String, _ y: String) -> Int { cmpKeys(natKey(x), natKey(y)) }

    /// Sortare stabilă după cheile naturale, ca `sortedWith` din Kotlin.
    static func natSorted(_ items: [String]) -> [String] {
        let keys: [[[UInt16]]] = items.map { natKey($0) }
        let idx: [Int] = Array(0..<items.count).sorted { i, j in
            let c = cmpKeys(keys[i], keys[j])
            return c != 0 ? c < 0 : i < j
        }
        return idx.map { items[$0] }
    }

    private static func blockEd(_ t: String, _ s: Int, _ e: Int, _ f: ([String]) -> [String]) -> Ed {
        let ch = Array(t)
        let (a, b) = Fmt.block(t, s, e)
        let out = f(KU.sub(ch, a, b).components(separatedBy: "\n")).joined(separator: "\n")
        return Ed(KU.sub(ch, 0, a) + out + KU.sub(ch, b, ch.count), a, a + out.count)
    }

    static func sortLines(_ t: String, _ s: Int, _ e: Int, _ desc: Bool = false) -> Ed {
        blockEd(t, s, e) { ls in
            let sorted = natSorted(ls)
            return desc ? Array(sorted.reversed()) : sorted
        }
    }

    static func uniqueLines(_ t: String, _ s: Int, _ e: Int) -> Ed {
        blockEd(t, s, e) { ls in
            var seen = Set<[UInt16]>()
            return ls.filter { seen.insert(Array($0.utf16)).inserted }
        }
    }

    static func reverseLines(_ t: String, _ s: Int, _ e: Int) -> Ed { blockEd(t, s, e) { Array($0.reversed()) } }
    static func trimLines(_ t: String, _ s: Int, _ e: Int) -> Ed { blockEd(t, s, e) { $0.map { KU.trimEndWS($0) } } }
    static func removeBlank(_ t: String, _ s: Int, _ e: Int) -> Ed { blockEd(t, s, e) { $0.filter { !KU.isBlank($0) } } }

    static func joinLines(_ t: String, _ s: Int, _ e: Int) -> Ed {
        blockEd(t, s, e) { ls in [ls.map { $0.trimmed }.filter { !$0.isEmpty }.joined(separator: " ")] }
    }

    private static let reSentence = RX("(?<=[.!?…])" + KU.WS + "+(?=" + KU.NWS + ")")
    private static let reSpaces = RX(KU.WS + "+")

    private static func splitRx(_ s: String, _ rx: RX) -> [String] {
        let ns = s as NSString
        var out: [String] = []
        var last = 0
        for m in rx.re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out.append(ns.substring(with: NSRange(location: last, length: m.range.location - last)))
            last = m.range.location + m.range.length
        }
        out.append(ns.substring(from: last))
        return out
    }

    static func splitSentences(_ t: String, _ s: Int, _ e: Int) -> Ed {
        blockEd(t, s, e) { ls in ls.flatMap { splitRx($0, reSentence) } }
    }

    static func duplicateLine(_ t: String, _ s: Int, _ e: Int) -> Ed {
        let ch = Array(t)
        let (a, b) = Fmt.block(t, s, e)
        let body = KU.sub(ch, a, b)
        let nt = KU.sub(ch, 0, b) + "\n" + body + KU.sub(ch, b, ch.count)
        return Ed(nt, b + 1, b + 1 + body.count)
    }

    static func deleteLine(_ t: String, _ s: Int, _ e: Int) -> Ed {
        let ch = Array(t)
        let (a, b) = Fmt.block(t, s, e)
        if b < ch.count { return Ed(KU.sub(ch, 0, a) + KU.sub(ch, b + 1, ch.count), a, a) }
        if a > 0 { return Ed(KU.sub(ch, 0, a - 1), a - 1, a - 1) }
        return Ed("", 0, 0)
    }

    private static func isWord(_ c: Character) -> Bool { KU.isLetterOrDigit(c) || c == "_" }

    /// kind: upper, lower, title, sentence. Fără selecție lucrează pe cuvântul de la cursor.
    static func changeCase(_ t: String, _ s: Int, _ e: Int, _ kind: String) -> Ed {
        let ch = Array(t)
        var a = s
        var b = e
        if a == b {
            while a > 0 && a - 1 < ch.count && isWord(ch[a - 1]) { a -= 1 }
            while b < ch.count && b >= 0 && isWord(ch[b]) { b += 1 }
            if a == b { return Ed(t, s, e) }
        }
        let src = KU.sub(ch, a, b)
        var out = ""
        switch kind {
        case "upper": out = src.uppercased()
        case "lower": out = KU.lower(src)
        case "title":
            var start = true
            for c in KU.lower(src) {
                if start && KU.isLetter(c) { out.append(KU.upperChar(c)) } else { out.append(c) }
                start = !isWord(c) && c != "'"
            }
        default:
            var start = true
            for c in KU.lower(src) {
                if start && KU.isLetter(c) {
                    out.append(KU.upperChar(c))
                    start = false
                } else {
                    out.append(c)
                    if c == "." || c == "!" || c == "?" || c == "\n" { start = true }
                }
            }
        }
        return Ed(KU.sub(ch, 0, a) + out + KU.sub(ch, b, ch.count), a, a + out.count)
    }

    // ---- reflow ----

    private static let reItem = RX("^(" + KU.WS + "*)([-*+]|[0-9]+[.)])" + KU.WS + "+(.*)$")
    private static let reQ = RX("^(" + KU.WS + #"*>"# + KU.WS + "?)(.*)$")
    private static let reRule = RX(#"^(-{3,}|\*{3,}|_{3,})$"#)
    private static let reFnDef = RX(#"^\[\^[^\]]+\]:"#)

    private static func isFence(_ l: String) -> Bool {
        let x = KU.trimStartWS(l)
        return x.hasPrefix("```") || x.hasPrefix("~~~")
    }

    private static func wordsWrap(_ prefix: String, _ indent: String, _ words: [String], _ width: Int?) -> [String] {
        if words.isEmpty { return [KU.trimEndWS(prefix)] }
        guard let w0 = width else { return [prefix + words.joined(separator: " ")] }
        var out: [String] = []
        var cur: String = prefix
        var curLen: Int = prefix.utf16.count
        var has = false
        for w in words {
            let wl = w.utf16.count
            if has && curLen + 1 + wl > w0 {
                out.append(cur)
                cur = indent
                curLen = indent.utf16.count
                has = false
            }
            if has { cur += " "; curLen += 1 }
            cur += w
            curLen += wl
            has = true
        }
        out.append(cur)
        return out
    }

    private static func wordList(_ s: String) -> [String] { splitRx(s.trimmed, reSpaces).filter { !$0.isEmpty } }

    /// Refă rândurile paragrafelor: width = lățimea maximă, sau nil = un paragraf pe o singură linie. Codul, titlurile, tabelele rămân.
    static func reflow(_ text: String, _ width: Int?) -> String {
        let start = Md.frontmatter(text).1
        let ls: [String] = text.components(separatedBy: "\n")
        var out: [String] = []
        var i = 0
        while i < start && i < ls.count { out.append(ls[i]); i += 1 }
        var prefix = ""
        var indent = ""
        var words: [String] = []
        var open = false
        var fence = false
        func flush() {
            if open { out.append(contentsOf: wordsWrap(prefix, indent, words, width)); open = false; words = [] }
        }
        var n = start
        while n < ls.count {
            let l = ls[n]
            n += 1
            if isFence(l) { flush(); fence.toggle(); out.append(l); continue }
            if fence { out.append(l); continue }
            let trimmed = l.trimmed
            let special: Bool = trimmed.isEmpty || trimmed.hasPrefix("#") || trimmed.hasPrefix("|") || trimmed.hasPrefix("<!--") || reRule.full(trimmed) != nil || reFnDef.test(trimmed)
            if special { flush(); out.append(l); continue }
            let item = reItem.full(l)
            let q = reQ.full(l)
            if let it = item {
                flush()
                let lead = it[1] + it[2] + " "
                prefix = lead
                indent = String(repeating: " ", count: lead.count)
                open = true
                words = wordList(it[3])
            } else if let qq = q {
                if open && prefix != qq[1] { flush() }
                if !open { prefix = qq[1]; indent = qq[1]; open = true }
                words.append(contentsOf: wordList(qq[2]))
            } else {
                if !open {
                    prefix = String(l.prefix(while: { $0 == " " || $0 == "\t" }))
                    indent = prefix
                    open = true
                }
                words.append(contentsOf: wordList(trimmed))
            }
        }
        flush()
        return out.joined(separator: "\n")
    }

    // ---- ghilimele tipografice ----

    static func quotePair(_ lang: String) -> [String] {
        switch lang {
        case "ro", "pl", "hr", "sr", "mk": return ["„", "”", "«", "»"]
        case "de", "cs", "sk": return ["„", "“", "‚", "‘"]
        case "fr": return ["«\u{00A0}", "\u{00A0}»", "‹\u{00A0}", "\u{00A0}›"]
        case "es", "it": return ["«", "»", "“", "”"]
        case "hu": return ["„", "”", "»", "«"]
        case "ru", "uk", "bg": return ["«", "»", "„", "“"]
        default: return ["“", "”", "‘", "’"]
        }
    }

    private static let protectedRe = RX(#"`[^`\n]*`|!?\[\[[^\]\n]*\]\]|\]\([^)\n]*\)|https?://[^"# + KU.WSC + #")>\]]+|<[^>\n]+>"#)

    private static let openers: [Character] = ["(", "[", "{", "—", "–", "\u{00A0}", "„", "«"]

    private static func typoSegment(_ s: String, _ q: [String]) -> String {
        let a = Array(s)
        var sb = ""
        var i = 0
        while i < a.count {
            let c = a[i]
            let prev: Character = i == 0 ? " " : a[i - 1]
            let opening: Bool = i == 0 || prev.isWhitespace || openers.contains(prev)
            if KU.startsWith(a, [".", ".", "."], i) { sb += "…"; i += 3 }
            else if KU.startsWith(a, ["-", "-", "-"], i) { sb += "—"; i += 3 }
            else if KU.startsWith(a, ["-", "-"], i) { sb += "–"; i += 2 }
            else if c == "\"" { sb += opening ? q[0] : q[1]; i += 1 }
            else if c == "'" {
                let next: Character = i + 1 < a.count ? a[i + 1] : " "
                if KU.isLetterOrDigit(prev) && KU.isLetterOrDigit(next) { sb += "’" } else { sb += opening ? q[2] : q[3] }
                i += 1
            } else { sb.append(c); i += 1 }
        }
        return sb
    }

    /// Ghilimele, linii și puncte de suspensie tipografice, după limbă; straight = revenire la semnele simple. Codul și adresele rămân.
    static func typography(_ text: String, _ lang: String, _ straight: Bool = false) -> String {
        if straight {
            var x = text
            let pairs: [(String, String)] = [("“", "\""), ("”", "\""), ("„", "\""), ("‘", "'"), ("’", "'"), ("…", "..."), ("—", "---"), ("–", "--"),
                                             ("«\u{00A0}", "\""), ("\u{00A0}»", "\""), ("«", "\""), ("»", "\"")]
            for p in pairs { x = KU.lit(x, p.0, p.1) }
            return x
        }
        let q = quotePair(lang)
        let start = Md.frontmatter(text).1
        let ls: [String] = text.components(separatedBy: "\n")
        var fence = false
        var out: [String] = []
        var i = 0
        for l in ls {
            defer { i += 1 }
            if i < start { out.append(l); continue }
            if isFence(l) { fence.toggle(); out.append(l); continue }
            if fence { out.append(l); continue }
            let ns = l as NSString
            var sb = ""
            var p = 0
            for m in protectedRe.re.matches(in: l, range: NSRange(location: 0, length: ns.length)) {
                sb += typoSegment(ns.substring(with: NSRange(location: p, length: m.range.location - p)), q)
                sb += ns.substring(with: m.range)
                p = m.range.location + m.range.length
            }
            sb += typoSegment(ns.substring(from: p), q)
            out.append(sb)
        }
        return out.joined(separator: "\n")
    }

    // ---- linter ----

    private static let reHeadLine = RX("^#{1,6}" + KU.WS + "+" + KU.NWS)
    private static let reBul = RX("^(" + KU.WS + "*)[*+](" + KU.WS + #"+)(?!\*)(.*)$"#)
    private static let reStars = RX(#"^(\*"# + KU.WS + "*){3,}$")
    private static let reHd = RX("^(#{1,6}" + KU.WS + "+.*?)" + KU.WS + "+#+" + KU.WS + "*$")
    private static let reNum = RX("^(" + KU.WS + "*)([0-9]+)([.)])(" + KU.WS + "+)(.*)$")

    private static func lastIsText(_ r: [String]) -> Bool { if let x = r.last { return !KU.isBlank(x) }; return false }
    private static func lastIsBlank(_ r: [String]) -> Bool { if let x = r.last { return KU.isBlank(x) }; return false }

    /// Curăță nota: spații de la capăt, linii goale multiple, linie goală în jurul titlurilor, marcaje de listă uniforme, numerotare continuă, un singur \n final.
    static func lint(_ text: String) -> String {
        let start = Md.frontmatter(text).1
        let ls: [String] = text.components(separatedBy: "\n")
        var cleaned: [String] = []
        var fence = false
        var cnt: [Int: Int] = [:]
        var i = 0
        while i < ls.count {
            var l = ls[i]
            if i < start { cleaned.append(KU.trimEndWS(l)); i += 1; continue }
            if isFence(l) { fence.toggle(); cleaned.append(KU.trimEndWS(l)); i += 1; continue }
            if fence { cleaned.append(l); i += 1; continue }
            let next: String = i + 1 < ls.count ? ls[i + 1] : ""
            let hard: Bool = l.hasSuffix("  ") && !l.hasSuffix("   ") && !KU.isBlank(l) && !KU.isBlank(next)
            l = KU.trimEndWS(l) + (hard ? "  " : "")
            if let bul = reBul.full(l), reStars.full(l.trimmed) == nil { l = bul[1] + "-" + bul[2] + bul[3] }
            if let hd = reHd.full(l) { l = hd[1] }
            if let num = reNum.full(l) {
                let ind = num[1].count
                for k in Array(cnt.keys) where k > ind { cnt[k] = nil }
                var n = 0
                var ok = true
                if let c = cnt[ind] { n = c + 1 } else if let v = Int(num[2]) { n = v } else { ok = false }
                if ok {
                    cnt[ind] = n
                    l = num[1] + String(n) + num[3] + num[4] + num[5]
                }
            } else if !KU.isBlank(l) {
                let ind = l.prefix(while: { $0 == " " || $0 == "\t" }).count
                for k in Array(cnt.keys) where k >= ind { cnt[k] = nil }
            }
            cleaned.append(l)
            i += 1
        }
        var r: [String] = []
        var inFence = false
        var afterHead = false
        var j = 0
        while j < cleaned.count {
            let l = cleaned[j]
            let fenceLine: Bool = j >= start && isFence(l)
            let inside: Bool = inFence || fenceLine
            if fenceLine { inFence.toggle() }
            let head: Bool = j >= start && !inside && reHeadLine.test(l)
            j += 1
            if afterHead && !KU.isBlank(l) && lastIsText(r) { r.append("") }
            afterHead = false
            if head && lastIsText(r) { r.append("") }
            if !inside && KU.isBlank(l) && lastIsBlank(r) { continue }
            r.append(l)
            if head { afterHead = true }
        }
        return KU.trim(r.joined(separator: "\n"), ["\n"]) + "\n"
    }
}

/// Fragmente de text cu variabile {{date}}, {{date:+3d:DD.MM.YYYY}}, {{time}}, {{title}}, {{weekday}}, {{selection}}, {{clipboard}}, {{uuid}}, {{cursor}}.
enum Snip {
    private static let re = RX(#"\{\{([A-Za-z]+)(?::([^}]*))?\}\}"#)
    private static let reRel = RX(#"^([+-][0-9]+[dwmy])(?::(.*))?$"#)

    private static func dateWith(_ arg: String?, _ base: String, _ time: String, _ lang: String) -> String {
        guard let a = arg, !a.isEmpty else { return base }
        if let m = reRel.full(a) {
            let d: String = DateX.natural(m[1], base) ?? base
            let f = m[2]
            return f.isEmpty ? d : DateX.format(d, f, time, lang)
        }
        return DateX.format(base, a, time, lang)
    }

    /// Întoarce (textul, poziția în caractere a lui {{cursor}} sau nil).
    static func expand(_ tpl: String, _ title: String, _ today: String, _ time: String = "00:00", _ lang: String = "en", _ selection: String = "", _ clipboard: String = "", _ uuid: String = "") -> (String, Int?) {
        var cursor: Int? = nil
        var sb = ""
        let ns = tpl as NSString
        var p = 0
        for m in re.re.matches(in: tpl, range: NSRange(location: 0, length: ns.length)) {
            sb += ns.substring(with: NSRange(location: p, length: m.range.location - p))
            p = m.range.location + m.range.length
            let key = ns.substring(with: m.range(at: 1)).lowercased()
            let g2: String = m.range(at: 2).location == NSNotFound ? "" : ns.substring(with: m.range(at: 2))
            let arg: String? = g2.isEmpty ? nil : g2
            switch key {
            case "date": sb += dateWith(arg, today, time, lang)
            case "time": sb += arg == nil ? time : DateX.format(today, arg ?? "", time, lang)
            case "yesterday": sb += DateX.addDays(today, -1)
            case "tomorrow": sb += DateX.addDays(today, 1)
            case "title": sb += title
            case "weekday": sb += DateX.weekdayName(DateX.weekday(today), lang)
            case "selection": sb += selection
            case "clipboard": sb += clipboard
            case "uuid": sb += uuid
            case "cursor": cursor = sb.count
            default: sb += ns.substring(with: m.range)
            }
        }
        sb += ns.substring(from: p)
        return (sb, cursor)
    }
}
