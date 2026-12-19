import Foundation

// Portul Swift al Markup.kt: parser tolerant pentru XML (ENEX, OPML) și HTML (pagini, favorite).
// Pozițiile sunt unități UTF-16 (ca în Kotlin); `\s` din Java e scris explicit (KU.WS), fiindcă ICU îl înțelege mai larg.

/// Un nod XML/HTML: element (`name` nevid) sau text (`name` gol, conținutul în `text`).
final class XNode {
    let name: String
    let attrs: [String: String]
    let text: String
    var kids: [XNode] = []

    init(_ name: String, _ attrs: [String: String] = [:], text: String = "") {
        self.name = name
        self.attrs = attrs
        self.text = text
    }

    var isText: Bool { name.isEmpty }
    func attr(_ k: String) -> String { attrs[k] ?? "" }
    func has(_ k: String) -> Bool { attrs[k] != nil }

    /// Toți descendenții cu numele dat, în ordinea documentului.
    func all(_ n: String) -> [XNode] {
        var out: [XNode] = []
        var st: [(XNode, Int)] = [(self, 0)]
        while let (x, i) = st.last {
            if i >= x.kids.count { st.removeLast(); continue }
            st[st.count - 1].1 = i + 1
            let k = x.kids[i]
            if k.name == n { out.append(k) }
            st.append((k, 0))
        }
        return out
    }

    func first(_ n: String) -> XNode? {
        var st: [(XNode, Int)] = [(self, 0)]
        while let (x, i) = st.last {
            if i >= x.kids.count { st.removeLast(); continue }
            st[st.count - 1].1 = i + 1
            let k = x.kids[i]
            if k.name == n { return k }
            st.append((k, 0))
        }
        return nil
    }

    func child(_ n: String) -> XNode? { kids.first { $0.name == n } }
    func children(_ n: String) -> [XNode] { kids.filter { $0.name == n } }

    /// Tot textul din interior, concatenat.
    func content() -> String {
        if isText { return text }
        return all("").map { $0.text }.joined()
    }
}

/// Căutări pe unități UTF-16, ca `String.indexOf`/`startsWith`/`substring` din Kotlin.
private enum MarkupKit {
    static func indexOf(_ a: [UInt16], _ c: UInt16, _ from: Int) -> Int {
        var k = max(from, 0)
        while k < a.count { if a[k] == c { return k }; k += 1 }
        return -1
    }

    private static func lc(_ u: UInt16) -> UInt16 { (u >= 65 && u <= 90) ? u + 32 : u }

    static func matches(_ a: [UInt16], _ p: [UInt16], _ at: Int, _ ci: Bool) -> Bool {
        if at < 0 || at + p.count > a.count { return false }
        var j = 0
        while j < p.count {
            let x = a[at + j]
            if x != p[j] && !(ci && ciEq(x, p[j])) { return false }
            j += 1
        }
        return true
    }

    /// `Char.equals(c, ignoreCase = true)` din Kotlin pentru un `c` ASCII mic: majuscula ASCII plus ſ (U+017F → S), ı (U+0131 → I) și İ (U+0130 → i).
    private static func ciEq(_ x: UInt16, _ c: UInt16) -> Bool {
        lc(x) == c || (c == 115 && x == 0x17F) || (c == 105 && (x == 0x131 || x == 0x130))
    }

    /// `indexOf(needle, from)`; cu `ci` și un ac scris cu litere mici ASCII, ca `ignoreCase = true`.
    static func find(_ a: [UInt16], _ needle: String, _ from: Int, _ ci: Bool = false) -> Int {
        let p = Array(needle.utf16)
        var k = max(from, 0)
        while k + p.count <= a.count {
            if matches(a, p, k, ci) { return k }
            k += 1
        }
        return -1
    }

    static func starts(_ a: [UInt16], _ p: String, _ at: Int) -> Bool { matches(a, Array(p.utf16), at, false) }

    static func str(_ a: [UInt16], _ from: Int, _ to: Int) -> String { String(decoding: a[from..<to], as: UTF16.self) }

    /// `^<([A-Za-z_][^\s/>]*)((?:"[^"]*"|'[^']*'|[^>"'])*)>` pe fereastra de 4000 de unități de la `i` (grupurile 1 și 2 + lungimea potrivirii).
    /// Scanner liniar cu același rezultat ca regexul (ICU e pătratic pe `<a<a<a…`): numele se scurtează doar până la un ghilimel, singurul caz în care rezultatul se schimbă.
    static func tag(_ a: [UInt16], _ i: Int, _ n: Int) -> (String, String, Int)? {
        let end = min(n, i + 4000)
        guard i + 1 < end, (a[i + 1] >= 65 && a[i + 1] <= 90) || (a[i + 1] >= 97 && a[i + 1] <= 122) || a[i + 1] == 95 else { return nil }
        var p = i + 2
        while p < end, !(a[p] == 32 || (a[p] >= 9 && a[p] <= 13) || a[p] == 47 || a[p] == 62) { p += 1 }
        func scan(_ s: Int) -> Int? {
            var j = s
            while j < end {
                let c = a[j]
                if c == 62 { return j }
                if c == 34 || c == 39 {
                    var k = j + 1
                    while k < end && a[k] != c { k += 1 }
                    if k >= end { return nil }
                    j = k + 1
                } else { j += 1 }
            }
            return nil
        }
        while true {
            if let e = scan(p) { return (str(a, i + 1, p), str(a, p, e), e + 1 - i) }
            var q = p - 1
            while q >= i + 2 && a[q] != 34 && a[q] != 39 { q -= 1 }
            if q < i + 2 { return nil }
            p = q
        }
    }
}

/// Parser tolerant pentru XML (ENEX, OPML) și HTML (pagini, favorite). Fără dependențe de platformă.
enum Markup {
    private static let VOID: Set<String> = ["br", "hr", "img", "input", "meta", "link", "source", "wbr", "area", "base", "col", "embed", "param", "track", "en-todo", "en-media"]
    private static let NAMED: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}", "copy": "©", "reg": "®", "hellip": "…",
        "mdash": "—", "ndash": "–", "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”", "laquo": "«", "raquo": "»",
        "euro": "€", "deg": "°", "middot": "·", "bull": "•", "trade": "™", "times": "×", "para": "¶", "sect": "§",
    ]

    private static let reEnt = RX(#"&(#[xX][0-9a-fA-F]+|#[0-9]+|[A-Za-z][A-Za-z0-9]*);"#)
    private static let reAttr = RX("([^" + KU.WSC + "=/>\"']+)(?:" + KU.WS + "*=" + KU.WS + "*(?:\"([^\"]*)\"|'([^']*)'|([^" + KU.WSC + ">]+)))?")

    static func unescape(_ s: String) -> String {
        if !s.utf16.contains(38) { return s }
        return reEnt.replace(s) { m in
            let g = m[1]
            if g.hasPrefix("#x") || g.hasPrefix("#X") {
                if let n = Int32(String(g.dropFirst(2)), radix: 16) { return cp(Int(n)) }
                return m[0]
            }
            if g.hasPrefix("#") {
                if let n = Int32(String(g.dropFirst())) { return cp(Int(n)) }
                return m[0]
            }
            return NAMED[g] ?? m[0]
        }
    }

    private static func cp(_ n: Int) -> String {
        if n >= 1 && n <= 0x10FFFF && !(n >= 0xD800 && n <= 0xDFFF), let u = Unicode.Scalar(UInt32(n)) { return String(Character(u)) }
        return ""
    }

    static func escape(_ s: String) -> String {
        KU.lit(KU.lit(KU.lit(KU.lit(s, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"), "\"", "&quot;")
    }

    private static func attrs(_ src: String, _ html: Bool) -> [String: String] {
        var out: [String: String] = [:]
        for m in reAttr.all(src) {
            let k = html ? KU.lower(m[1]) : m[1]
            let v = !m[2].isEmpty ? m[2] : (!m[3].isEmpty ? m[3] : m[4])
            out[k] = unescape(v)
        }
        return out
    }

    static func parse(_ src: String, _ html: Bool) -> XNode {
        let root = XNode("#root")
        var stack: [XNode] = [root]
        let s = Array(src.utf16)
        let n = s.count
        var i = 0
        let stops: Set<String> = ["ul", "ol", "table", "dl", "body", "blockquote"]

        func addText(_ t: String) { if !t.isEmpty { stack[stack.count - 1].kids.append(XNode("", text: t)) } }
        func popTo(_ k: Int) { while stack.count > k { stack.removeLast() } }
        func closeTo(_ nm: String) {
            var k = stack.count - 1
            while k > 0 && stack[k].name != nm { k -= 1 }
            if k <= 0 { return }
            popTo(k)
        }
        func nearest(_ names: Set<String>, _ stop: Set<String>) -> Int {
            var k = stack.count - 1
            while k > 0 {
                if names.contains(stack[k].name) { return k }
                if stop.contains(stack[k].name) { return -1 }
                k -= 1
            }
            return -1
        }
        func autoClose(_ nm: String) {
            switch nm {
            case "li": let k = nearest(["li"], stops); if k > 0 { popTo(k) }
            case "dt", "dd": let k = nearest(["dt", "dd"], stops); if k > 0 { popTo(k) }
            case "p": if stack.count > 1 && stack[stack.count - 1].name == "p" { popTo(stack.count - 1) }
            case "tr": let k = nearest(["tr"], ["table"]); if k > 0 { popTo(k) }
            case "td", "th": let k = nearest(["td", "th"], ["tr", "table"]); if k > 0 { popTo(k) }
            default: break
            }
        }

        while i < n {
            let lt = MarkupKit.indexOf(s, 60, i)
            if lt < 0 { addText(unescape(MarkupKit.str(s, i, n))); break }
            if lt > i { addText(unescape(MarkupKit.str(s, i, lt))) }
            i = lt
            if MarkupKit.starts(s, "<!--", i) {
                let e = MarkupKit.find(s, "-->", i + 4)
                i = e < 0 ? n : e + 3
            } else if MarkupKit.starts(s, "<![CDATA[", i) {
                let e = MarkupKit.find(s, "]]>", i + 9)
                addText(MarkupKit.str(s, i + 9, e < 0 ? n : e))
                i = e < 0 ? n : e + 3
            } else if MarkupKit.starts(s, "<!", i) || MarkupKit.starts(s, "<?", i) {
                let e = MarkupKit.indexOf(s, 62, i)
                i = e < 0 ? n : e + 1
            } else if MarkupKit.starts(s, "</", i) {
                let e = MarkupKit.indexOf(s, 62, i)
                let raw = KA.trim(MarkupKit.str(s, i + 2, e < 0 ? n : e))
                closeTo(html ? KU.lower(raw) : raw)
                i = e < 0 ? n : e + 1
            } else {
                guard let m = MarkupKit.tag(s, i, n) else { addText("<"); i += 1; continue }
                let nm = html ? KU.lower(m.0) : m.0
                var rest = m.1
                let trimmedRest = Array(KA.trimEnd(rest).utf16)
                let selfClose = trimmedRest.last == 47
                if selfClose { rest = String(decoding: trimmedRest.dropLast(), as: UTF16.self) }
                i += m.2
                if html { autoClose(nm) }
                let el = XNode(nm, attrs(rest, html))
                stack[stack.count - 1].kids.append(el)
                if html && (nm == "script" || nm == "style") {
                    let e = MarkupKit.find(s, "</" + nm, i, true)
                    let end = e < 0 ? n : e
                    if end > i { el.kids.append(XNode("", text: MarkupKit.str(s, i, end))) }
                    let g = MarkupKit.indexOf(s, 62, end)
                    i = g < 0 ? n : g + 1
                    continue
                }
                if !selfClose && !(html && VOID.contains(nm)) { stack.append(el) }
            }
        }
        return root
    }
}
