import Foundation

// Portul Swift al Fmt.kt: formatare, titluri, liste, apeluri, cuprins, note de subsol, legături.
// Pozițiile s/e sunt deplasări în CARACTERE Swift (ca în LineOps), nu în unități UTF-16.

/// Rezultatul unei operații de editare: textul nou și selecția (indici în text).
struct Ed { var text: String; var s: Int; var e: Int }

extension Ed {
    init(_ text: String, _ s: Int, _ e: Int) { self.init(text: text, s: s, e: e) }
}

/// Ajutoare care oglindesc semantica Kotlin: tăieri, tăieturi sigure, clase `\s` ca în Java (doar ASCII; NBSP nu e spațiu).
enum KU {
    static let WS = #"[ \t\n\x0B\f\r]"#
    static let NWS = #"[^ \t\n\x0B\f\r]"#
    /// Interiorul unei clase de caractere cu spațiile Java (pentru `[^…]`).
    static let WSC = #" \t\n\x0B\f\r"#

    /// substring tolerant: indicii se limitează la text (Kotlin ar fi aruncat excepție).
    static func sub(_ a: [Character], _ i: Int, _ j: Int) -> String {
        let n = a.count
        let x = max(0, min(i, n))
        let y = max(x, min(j, n))
        return String(a[x..<y])
    }

    static func trimStart(_ s: String, _ cs: [Character]) -> String {
        var a = Array(s)
        var k = 0
        while k < a.count && cs.contains(a[k]) { k += 1 }
        a.removeFirst(k)
        return String(a)
    }

    static func trimEnd(_ s: String, _ cs: [Character]) -> String {
        var a = Array(s)
        while let l = a.last, cs.contains(l) { a.removeLast() }
        return String(a)
    }

    static func trim(_ s: String, _ cs: [Character]) -> String { trimStart(trimEnd(s, cs), cs) }

    /// Kotlin `trimEnd()`: scoate spațiile albe (Unicode) de la capăt.
    static func trimEndWS(_ s: String) -> String {
        var a = Array(s)
        while let l = a.last, l.isWhitespace { a.removeLast() }
        return String(a)
    }

    static func isBlank(_ s: String) -> Bool { s.trimmed.isEmpty }

    /// Înlocuire literală (fără echivalențe canonice), ca `String.replace` din Kotlin.
    static func lit(_ s: String, _ a: String, _ b: String) -> String {
        s.replacingOccurrences(of: a, with: b, options: .literal)
    }

    static func rep(_ s: String, _ n: Int) -> String { n > 0 ? String(repeating: s, count: n) : "" }

    static func startsWith(_ a: [Character], _ p: [Character], _ at: Int = 0) -> Bool {
        if at < 0 || at + p.count > a.count { return false }
        var k = 0
        while k < p.count { if a[at + k] != p[k] { return false }; k += 1 }
        return true
    }

    static func endsWith(_ a: [Character], _ p: [Character]) -> Bool { startsWith(a, p, a.count - p.count) }

    static func indexOf(_ a: [Character], _ needle: [Character], _ from: Int = 0) -> Int {
        if needle.isEmpty { return min(max(from, 0), a.count) }
        var i = max(from, 0)
        while i + needle.count <= a.count {
            if startsWith(a, needle, i) { return i }
            i += 1
        }
        return -1
    }

    static func startsWithStr(_ s: String, _ p: String) -> Bool { startsWith(Array(s), Array(p)) }

    /// Primul indice al lui `c` în `s`, sau -1.
    static func indexOfChar(_ s: String, _ c: Character) -> Int {
        var i = 0
        for x in s { if x == c { return i }; i += 1 }
        return -1
    }

    /// Potrivire de regex pe text mascat (cod, comentarii) cu poziții în caractere; grupurile vin din textul mascat, ca în Kotlin.
    struct MHit { var start: Int; var end: Int; var g: [String] }

    static func maskedHits(_ t: String, _ chars: [Character], _ rx: RX) -> [MHit] {
        var m: String = Md.mask(t)
        if m.count != chars.count { m = t }
        let ns = m as NSString
        var map: [Int] = []
        var ci = 0
        for c in m {
            let n = String(c).utf16.count
            var k = 0
            while k < n { map.append(ci); k += 1 }
            ci += 1
        }
        map.append(ci)
        var out: [MHit] = []
        for r in rx.re.matches(in: m, range: NSRange(location: 0, length: ns.length)) {
            var g: [String] = []
            var i = 0
            while i < r.numberOfRanges {
                let rg = r.range(at: i)
                g.append(rg.location == NSNotFound ? "" : ns.substring(with: rg))
                i += 1
            }
            let a = map[min(r.range.location, map.count - 1)]
            let b = map[min(r.range.location + r.range.length, map.count - 1)]
            out.append(MHit(start: a, end: b, g: g))
        }
        return out
    }
}

/// Operații de editare pe text (formatare, titluri, liste, apeluri, cuprins, note de subsol, legături).
enum Fmt {
    private static func lsA(_ a: [Character], _ i: Int) -> Int {
        if i <= 0 { return 0 }
        var k = min(i, a.count) - 1
        while k >= 0 { if a[k] == "\n" { return k + 1 }; k -= 1 }
        return 0
    }

    private static func leA(_ a: [Character], _ i: Int) -> Int {
        var k = max(0, min(i, a.count))
        while k < a.count { if a[k] == "\n" { return k }; k += 1 }
        return a.count
    }

    static func lineStart(_ t: String, _ i: Int) -> Int { lsA(Array(t), i) }
    static func lineEnd(_ t: String, _ i: Int) -> Int { leA(Array(t), i) }

    private static func blockA(_ a: [Character], _ s: Int, _ e: Int) -> (Int, Int) {
        var end = e
        if e > s && e > 0 && e - 1 < a.count && a[e - 1] == "\n" { end = e - 1 }
        return (lsA(a, s), leA(a, end))
    }

    /// Blocul de linii atinse de selecție: (început, sfârșit fără \n). O selecție care se termină chiar după un \n nu intră în linia următoare.
    static func block(_ t: String, _ s: Int, _ e: Int) -> (Int, Int) { blockA(Array(t), s, e) }

    static func mapLines(_ t: String, _ s: Int, _ e: Int, _ f: (String, Int) -> String) -> Ed {
        let ch = Array(t)
        let (a, b) = blockA(ch, s, e)
        var parts: [String] = []
        var i = 0
        for l in KU.sub(ch, a, b).components(separatedBy: "\n") { parts.append(f(l, i)); i += 1 }
        let out = parts.joined(separator: "\n")
        return Ed(KU.sub(ch, 0, a) + out + KU.sub(ch, b, ch.count), a, a + out.count)
    }

    static func insert(_ t: String, _ s: Int, _ e: Int, _ str: String) -> Ed {
        let ch = Array(t)
        return Ed(KU.sub(ch, 0, s) + str + KU.sub(ch, e, ch.count), s + str.count, s + str.count)
    }

    /// Pune/scoate o pereche de semne în jurul selecției (fără selecție: inserează perechea și așază cursorul între ele).
    static func wrap(_ t: String, _ s: Int, _ e: Int, _ l: String, _ r: String? = nil) -> Ed {
        let rr: String = r ?? l
        let ch = Array(t)
        let la = Array(l), ra = Array(rr)
        if s == e { return Ed(KU.sub(ch, 0, s) + l + rr + KU.sub(ch, e, ch.count), s + la.count, s + la.count) }
        let selA = Array(KU.sub(ch, s, e))
        let sel = String(selA)
        let star = Array("**")
        let italicInBold: Bool = l == "*" && rr == "*" && KU.startsWith(selA, star) && KU.endsWith(selA, star) && !KU.startsWith(selA, Array("***"))
        if !italicInBold && selA.count >= la.count + ra.count && KU.startsWith(selA, la) && KU.endsWith(selA, ra) {
            let inner = KU.sub(selA, la.count, selA.count - ra.count)
            return Ed(KU.sub(ch, 0, s) + inner + KU.sub(ch, e, ch.count), s, s + inner.count)
        }
        if !italicInBold && s >= la.count && e + ra.count <= ch.count && KU.startsWith(ch, la, s - la.count) && KU.startsWith(ch, ra, e) {
            return Ed(KU.sub(ch, 0, s - la.count) + sel + KU.sub(ch, e + ra.count, ch.count), s - la.count, e - la.count)
        }
        return Ed(KU.sub(ch, 0, s) + l + sel + rr + KU.sub(ch, e, ch.count), s + la.count, e + la.count)
    }

    private static let reClear = RX(#"\*\*|~~|==|%%|`|\*(?="# + KU.NWS + #")|(?<="# + KU.NWS + #")\*"#)

    /// Scoate semnele de formatare (**, *, ~~, ==, `, %%) din selecție, sau din linia curentă.
    static func clearFormat(_ t: String, _ s: Int, _ e: Int) -> Ed {
        let ch = Array(t)
        let a: Int = s == e ? lsA(ch, s) : s
        let b: Int = s == e ? leA(ch, s) : e
        let out = reClear.replace(KU.sub(ch, a, b)) { _ in "" }
        return Ed(KU.sub(ch, 0, a) + out + KU.sub(ch, b, ch.count), a, a + out.count)
    }

    private static let reHead = RX("^(" + KU.WS + "{0,3})(#{1,6})" + KU.WS + "+(.*)$")

    /// Nivelul titlului liniei (1–6) sau 0.
    static func headingLevel(_ line: String) -> Int { reHead.full(line)?[2].count ?? 0 }

    /// Fixează nivelul titlului (0 = text obișnuit) pe liniile selectate.
    static func setHeading(_ t: String, _ s: Int, _ e: Int, _ level: Int) -> Ed {
        let lv = min(max(level, 0), 6)
        return mapLines(t, s, e) { l, _ in
            let plain: String = reHead.full(l)?[3] ?? l
            if lv == 0 || KU.isBlank(plain) { return plain }
            return KU.rep("#", lv) + " " + plain
        }
    }

    /// delta < 0: titlu mai important (mai puține #); delta > 0: mai puțin important. Liniile care nu sunt titluri rămân.
    static func shiftHeading(_ t: String, _ s: Int, _ e: Int, _ delta: Int) -> Ed {
        mapLines(t, s, e) { l, _ in
            guard let m = reHead.full(l) else { return l }
            let n: Int = m[2].count + delta
            if n < 1 { return m[3] }
            return KU.rep("#", min(n, 6)) + " " + m[3]
        }
    }

    private static let reTask = RX("^(" + KU.WS + "*)[-*+]" + KU.WS + #"+\[.\]"# + KU.WS + "+")
    private static let reBullet = RX("^(" + KU.WS + "*)[-*+]" + KU.WS + #"+(?!\[.\]"# + KU.WS + ")")
    private static let reNum = RX("^(" + KU.WS + "*)[0-9]+[.)]" + KU.WS + "+")
    private static let reQuote = RX("^(" + KU.WS + "*)>" + KU.WS + "?")

    private static func stripList(_ l: String) -> String {
        for re in [reTask, reBullet, reNum] {
            if let g = re.first(l) { return g[1] + String(l.dropFirst(g[0].count)) }
        }
        return l
    }

    /// kind: "bullet", "number" sau "check". Dacă toate liniile nevide au deja marcajul, îl scoate.
    static func toggleList(_ t: String, _ s: Int, _ e: Int, _ kind: String) -> Ed {
        let ch = Array(t)
        let (a, b) = blockA(ch, s, e)
        let ls: [String] = KU.sub(ch, a, b).components(separatedBy: "\n").filter { !KU.isBlank($0) }
        let re: RX = kind == "number" ? reNum : (kind == "check" ? reTask : reBullet)
        let all: Bool = !ls.isEmpty && ls.allSatisfy { re.test($0) }
        var n = 0
        return mapLines(t, s, e) { l, _ in
            if KU.isBlank(l) { return l }
            let base = stripList(l)
            if all { return base }
            let bc = Array(base)
            var k = 0
            while k < bc.count && (bc[k] == " " || bc[k] == "\t") { k += 1 }
            let ind = KU.sub(bc, 0, k)
            let rest = KU.sub(bc, k, bc.count)
            n += 1
            switch kind {
            case "number": return ind + String(n) + ". " + rest
            case "check": return ind + "- [ ] " + rest
            default: return ind + "- " + rest
            }
        }
    }

    private static func unquote(_ l: String) -> String {
        guard let g = reQuote.first(l) else { return l }
        return String(l.dropFirst(g[0].count))
    }

    static func toggleQuote(_ t: String, _ s: Int, _ e: Int) -> Ed {
        let ch = Array(t)
        let (a, b) = blockA(ch, s, e)
        let ls: [String] = KU.sub(ch, a, b).components(separatedBy: "\n")
        let all: Bool = !ls.isEmpty && ls.allSatisfy { reQuote.test($0) }
        return mapLines(t, s, e) { l, _ in
            if !all { return "> " + l }
            guard let g = reQuote.first(l) else { return l }
            return g[1] + String(l.dropFirst(g[0].count))
        }
    }

    static func codeBlock(_ t: String, _ s: Int, _ e: Int, _ lang: String) -> Ed {
        let ch = Array(t)
        let (a, b) = blockA(ch, s, e)
        let body = KU.sub(ch, a, b)
        let open = "```" + lang + "\n"
        let mid: String = body.isEmpty ? "\n" : body + "\n"
        let ins = open + mid + "```"
        let nt = KU.sub(ch, 0, a) + ins + KU.sub(ch, b, ch.count)
        if body.isEmpty { return Ed(nt, a + open.count, a + open.count) }
        return Ed(nt, a + open.count, a + open.count + body.count)
    }

    static func horizontalRule(_ t: String, _ s: Int) -> Ed {
        let ch = Array(t)
        let at = leA(ch, s)
        let ins = "\n\n---\n"
        return Ed(KU.sub(ch, 0, at) + ins + KU.sub(ch, at, ch.count), at + ins.count, at + ins.count)
    }

    static let calloutTypes: [String] = ["note", "abstract", "info", "todo", "tip", "success", "question", "warning", "failure", "danger", "bug", "example", "quote"]

    /// Transformă liniile selectate (sau linia curentă) într-un apel „> [!tip]- Titlu”. fold: "", "+" sau "-".
    static func callout(_ t: String, _ s: Int, _ e: Int, _ type: String, _ title: String = "", _ fold: String = "") -> Ed {
        let ch = Array(t)
        let (a, b) = blockA(ch, s, e)
        let body: [String] = KU.sub(ch, a, b).components(separatedBy: "\n").map { unquote($0) }.filter { !KU.isBlank($0) }
        let ttl: String = KU.isBlank(title) ? "" : " " + title.trimmed
        let head = "> [!" + type.lowercased() + "]" + fold + ttl
        let out = ([head] + body.map { "> " + $0 }).joined(separator: "\n")
        return Ed(KU.sub(ch, 0, a) + out + KU.sub(ch, b, ch.count), a + out.count, a + out.count)
    }

    private static let reCalloutHead = RX("^" + KU.WS + "*>" + KU.WS + #"*\[!.+\]"#)

    /// Scoate apelul: elimină linia „[!tip]” și marcajul „>” de pe restul.
    static func unCallout(_ t: String, _ s: Int, _ e: Int) -> Ed {
        let ch = Array(t)
        let (a, b) = blockA(ch, s, e)
        let ls: [String] = KU.sub(ch, a, b).components(separatedBy: "\n").filter { !reCalloutHead.test($0) }.map { unquote($0) }
        let out = ls.joined(separator: "\n")
        return Ed(KU.sub(ch, 0, a) + out + KU.sub(ch, b, ch.count), a, a + out.count)
    }

    static let TOC_A = "<!-- toc -->"
    static let TOC_B = "<!-- /toc -->"

    private static let reBrackets = RX(#"\[\[|\]\]|[#^|\[\]]"#)
    private static let reSlugOut = RX(#"[^\p{L}\p{N}"# + KU.WSC + #"\-]"#)
    private static let reSpaces = RX(KU.WS + "+")

    private static func cleanHeading(_ h: String) -> String {
        var x = reBrackets.replace(h) { _ in "" }
        x = KU.lit(x, "**", "")
        x = KU.lit(x, "`", "")
        x = KU.lit(x, "==", "")
        return x.trimmed
    }

    private static func slug(_ h: String) -> String {
        let low = cleanHeading(h).lowercased()
        let kept = reSlugOut.replace(low) { _ in "" }.trimmed
        return reSpaces.replace(kept) { _ in "-" }
    }

    /// Cuprinsul (listă de legături către titluri), între marcajele <!-- toc -->. style: "wiki" sau "md". nil = nu există titluri.
    static func toc(_ t: String, _ at: Int, _ maxLevel: Int = 3, _ style: String = "wiki") -> Ed? {
        let hs: [VHeading] = Md.parse(t).headings
        if hs.isEmpty { return nil }
        let ones: Int = hs.filter { $0.level == 1 }.count
        let lo: Int = ones == 1 ? 2 : (hs.map { $0.level }.min() ?? 1)
        let hi: Int = min(max(maxLevel, lo), 6)
        let items: [VHeading] = hs.filter { $0.level >= lo && $0.level <= hi }
        if items.isEmpty { return nil }
        var rows: [String] = []
        for h in items {
            let ind = KU.rep("  ", h.level - lo)
            let c = cleanHeading(h.text)
            if style == "md" { rows.append(ind + "- [" + c + "](#" + slug(h.text) + ")") } else { rows.append(ind + "- [[#" + c + "]]") }
        }
        let blk = TOC_A + "\n" + rows.joined(separator: "\n") + "\n" + TOC_B
        let ch = Array(t)
        let i = KU.indexOf(ch, Array(TOC_A))
        let j = KU.indexOf(ch, Array(TOC_B))
        if i >= 0 && j > i {
            let nt = KU.sub(ch, 0, i) + blk + KU.sub(ch, j + TOC_B.count, ch.count)
            return Ed(nt, i + blk.count, i + blk.count)
        }
        let ls = lsA(ch, at)
        let ins = blk + "\n"
        return Ed(KU.sub(ch, 0, ls) + ins + KU.sub(ch, ls, ch.count), ls + ins.count, ls + ins.count)
    }

    private static let reNumbering = RX("^[0-9]+(\\.[0-9]+)*\\.?" + KU.WS + "+")

    /// Numerotează titlurile (1, 1.1, 1.1.1); un singur H1 rămâne nenumerotat. remove = scoate numerotarea.
    static func numberHeadings(_ t: String, _ remove: Bool = false) -> String {
        let hs: [VHeading] = Md.parse(t).headings
        if hs.isEmpty { return t }
        let ones: Int = hs.filter { $0.level == 1 }.count
        let lo: Int = ones == 1 ? 2 : (hs.map { $0.level }.min() ?? 1)
        var lines: [String] = t.components(separatedBy: "\n")
        var c = [Int](repeating: 0, count: 8)
        for h in hs {
            if h.line < 0 || h.line >= lines.count { continue }
            guard let m = reHead.full(lines[h.line]) else { continue }
            var txt: String = m[3]
            if let g = reNumbering.first(txt) { txt = String(txt.dropFirst(g[0].count)) }
            if h.level < lo || remove { lines[h.line] = m[2] + " " + txt; continue }
            c[h.level] += 1
            var k = h.level + 1
            while k <= 7 { c[k] = 0; k += 1 }
            var parts: [String] = []
            var lv = lo
            while lv <= h.level { parts.append(String(max(1, c[lv]))); lv += 1 }
            lines[h.line] = m[2] + " " + parts.joined(separator: ".") + " " + txt
        }
        return lines.joined(separator: "\n")
    }

    private static let reRef = RX(#"\[\^([^\]"# + KU.WSC + #"]+)\](?!:)"#)
    private static let reDef = RX(#"^\[\^([^\]"# + KU.WSC + #"]+)\]:"# + KU.WS + "?(.*)$")
    private static let reFnNum = RX(#"\[\^([0-9]+)\]"#)

    private static func maxFootnote(_ t: String) -> Int {
        var best = 0
        for g in reFnNum.all(t) { if let v = Int(g[1]) { best = max(best, v) } }
        return best
    }

    /// Notă de subsol nouă: referința [^n] la cursor și definiția „[^n]: ” la sfârșitul notei.
    static func footnoteNew(_ t: String, _ s: Int, _ e: Int) -> Ed {
        let n = maxFootnote(t) + 1
        let ch = Array(t)
        let withRef = KU.sub(ch, 0, e) + "[^" + String(n) + "]" + KU.sub(ch, e, ch.count)
        let trimmed = KU.trimEnd(withRef, ["\n"])
        let last = trimmed.afterLast("\n")
        let sep: String = reDef.test(last) ? "\n" : "\n\n"
        let nt = trimmed + sep + "[^" + String(n) + "]: "
        return Ed(nt, nt.count, nt.count)
    }

    /// Renumerotează notele de subsol în ordinea apariției și strânge definițiile la sfârșit.
    static func footnotesRenumber(_ t: String) -> String {
        var orderKeys: [String] = []
        var order: [String: Int] = [:]
        var body: [String] = []
        var defKeys: [String] = []
        var defs: [String: [String]] = [:]
        var cur: String? = nil
        for l in t.components(separatedBy: "\n") {
            if let d = reDef.full(l) {
                cur = d[1]
                if defs[d[1]] == nil { defKeys.append(d[1]) }
                defs[d[1]] = [d[2]]
                continue
            }
            if let c = cur, l.hasPrefix("    ") || l.hasPrefix("\t") { defs[c, default: []].append(l.trimmed); continue }
            if cur != nil && KU.isBlank(l) { continue }
            cur = nil
            body.append(l)
        }
        for l in body {
            for g in reRef.all(l) where order[g[1]] == nil { orderKeys.append(g[1]); order[g[1]] = orderKeys.count }
        }
        if order.isEmpty && defs.isEmpty { return t }
        let fixed: [String] = body.map { l in reRef.replace(l) { g in "[^" + (order[g[1]].map { String($0) } ?? g[1]) + "]" } }
        var sb: String = KU.trimEnd(fixed.joined(separator: "\n"), ["\n"])
        sb += "\n"
        var written = Set<String>()
        for old in orderKeys {
            if let d = defs[old] { sb += "\n[^" + String(order[old] ?? 0) + "]: " + d.joined(separator: "\n    "); written.insert(old) }
        }
        for old in defKeys where !written.contains(old) {
            sb += "\n[^" + old + "]: " + (defs[old] ?? []).joined(separator: "\n    ")
        }
        return KU.trimEnd(sb, ["\n"]) + "\n"
    }

    private static let reInlineFn = RX(#"\^\[([^\]\n]+)\]"#)

    /// ^[text în linie] devine [^n] cu definiție la sfârșit.
    static func inlineFootnotes(_ t: String) -> String {
        if !reInlineFn.test(t) { return t }
        var n = maxFootnote(t)
        var defs: [String] = []
        let body = reInlineFn.replace(t) { g in
            n += 1
            defs.append("[^" + String(n) + "]: " + g[1])
            return "[^" + String(n) + "]"
        }
        return KU.trimEnd(body, ["\n"]) + "\n\n" + defs.joined(separator: "\n") + "\n"
    }

    /// Înlocuiește doar în afara codului (``` și `…`), a comentariilor %%…%% și a front matter-ului; `f` primește grupurile potrivirii.
    private static func replaceMasked(_ t: String, _ rx: RX, _ f: ([String]) -> String) -> String {
        let ch = Array(t)
        let ms = KU.maskedHits(t, ch, rx)
        if ms.isEmpty { return t }
        var sb = ""
        var p = 0
        for m in ms {
            sb += KU.sub(ch, p, m.start)
            sb += f(m.g)
            p = m.end
        }
        sb += KU.sub(ch, p, ch.count)
        return sb
    }

    private static func encodeSpaces(_ s: String) -> String { KU.lit(s, " ", "%20") }

    private static let reWiki = RX(#"(?<!!)\[\[([^\[\]\n]+)\]\]"#)
    private static let reMdLink = RX(#"(?<!!)\[([^\]\n]*)\]\(([^)"# + KU.WSC + #"]+)\)"#)
    private static let reUrl = RX(#"(?<![(\[<"'=])\bhttps?://[^"# + KU.WSC + #")>\]]+"#)

    /// [[Notă|alias]] → [alias](Notă.md), [[Notă#Titlu]] → [Notă](Notă.md#Titlu); încorporările rămân.
    static func wikiToMd(_ t: String) -> String {
        replaceMasked(t, reWiki) { g in
            let inner = g[1]
            let hasBar = inner.contains("|")
            let core: String = hasBar ? inner.before("|") : inner
            let alias: String = hasBar ? inner.after("|").trimmed : ""
            let hasHash = core.contains("#")
            let target: String = (hasHash ? core.before("#") : core).trimmed
            let head: String = hasHash ? "#" + core.after("#") : ""
            let fallback: String = KU.isBlank(target) ? core.trimmed : target
            let text: String = KU.isBlank(alias) ? fallback : alias
            let ext: String = KU.isBlank(target) ? "" : ".md"
            return "[" + text + "](" + encodeSpaces(target) + ext + encodeSpaces(head) + ")"
        }
    }

    /// [text](Notă.md#Titlu) → [[Notă#Titlu|text]]; legăturile web și imaginile rămân.
    static func mdToWiki(_ t: String) -> String {
        replaceMasked(t, reMdLink) { g in
            let text = g[1]
            let dest = g[2]
            if dest.contains("://") || dest.hasPrefix("mailto:") { return g[0] }
            let dec = KU.lit(dest, "%20", " ")
            let hasHash = dec.contains("#")
            let path: String = (hasHash ? dec.before("#") : dec).removingSuffix(".md")
            let head: String = hasHash ? "#" + dec.after("#") : ""
            let name: String = KU.isBlank(path) ? "" : path
            let alias: String = (KU.isBlank(text) || text == name) ? "" : "|" + text
            return "[[" + name + head + alias + "]]"
        }
    }

    /// Adresele web goale devin legături [gazdă](adresă).
    static func linkUrls(_ t: String) -> String {
        replaceMasked(t, reUrl) { g in
            let whole = g[0]
            let u = KU.trimEnd(whole, [".", ",", ";", ":", "!", "?"])
            let rest = String(whole.dropFirst(u.count))
            let host = u.after("://").before("/").removingPrefix("www.")
            return "[" + host + "](" + u + ")" + rest
        }
    }
}
