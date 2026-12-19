import Foundation

// Portul Swift al Import.kt (1/4): INote, Iso, Enex, OpmlIn. `IX` adună ajutoarele comune importurilor și reparațiilor:
// semantica Kotlin/Java pe care Swift (șiruri pe caractere, „\r\n” = un singur caracter) sau ICU (\s, \d, `.`) o tratează altfel.

enum IX {
    /// Clasa `.` din Java (fără DOTALL): orice în afară de \n, \r, \u0085, \u2028, \u2029 (ICU exclude și \u000B, \u000C).
    static let DOT = #"[^\n\r\u0085\u2028\u2029]"#

    private static func s16(_ u: ArraySlice<UInt16>) -> String { String(decoding: u, as: UTF16.self) }

    private static func idx(_ u: [UInt16], _ p: [UInt16], _ from: Int = 0) -> Int {
        var k = max(from, 0)
        while k + p.count <= u.count {
            var j = 0
            while j < p.count && u[k + j] == p[j] { j += 1 }
            if j == p.count { return k }
            k += 1
        }
        return -1
    }

    private static func lastIdx(_ u: [UInt16], _ p: [UInt16]) -> Int {
        var k = u.count - p.count
        while k >= 0 {
            var j = 0
            while j < p.count && u[k + j] == p[j] { j += 1 }
            if j == p.count { return k }
            k -= 1
        }
        return -1
    }

    /// `split(delim)` cu delimitator literal: păstrează șirurile goale, caută pe unități UTF-16.
    static func split(_ s: String, _ d: String) -> [String] {
        let u = Array(s.utf16), p = Array(d.utf16)
        var out: [String] = []
        var from = 0
        while true {
            let k = idx(u, p, from)
            if k < 0 { break }
            out.append(s16(u[from..<k]))
            from = k + p.count
        }
        out.append(s16(u[from...]))
        return out
    }

    /// `String.split("\n")`: păstrează șirurile goale; „\r” rămâne în linii („\r\n” nu e un singur caracter aici).
    static func splitLF(_ s: String) -> [String] {
        var out: [String] = []
        var cur = String.UnicodeScalarView()
        for u in s.unicodeScalars {
            if u.value == 10 { out.append(String(cur)); cur = String.UnicodeScalarView() } else { cur.append(u) }
        }
        out.append(String(cur))
        return out
    }

    /// `lines()`/`lineSequence()`: desparte la „\r\n”, „\n” sau „\r”.
    static func lines(_ s: String) -> [String] {
        var out: [String] = []
        var cur = String.UnicodeScalarView()
        var prevCR = false
        for u in s.unicodeScalars {
            if u.value == 10 && prevCR { prevCR = false; continue }
            prevCR = false
            if u.value == 10 || u.value == 13 { out.append(String(cur)); cur = String.UnicodeScalarView(); prevCR = u.value == 13 } else { cur.append(u) }
        }
        out.append(String(cur))
        return out
    }

    /// `split(Regex)` din Kotlin (fără limită): păstrează șirurile goale, inclusiv de la capete.
    static func split(_ s: String, _ rx: RX) -> [String] {
        let ns = s as NSString
        let ms = rx.re.matches(in: s, range: NSRange(location: 0, length: ns.length))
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

    static func starts(_ s: String, _ p: String) -> Bool { s.utf16.starts(with: p.utf16) }
    static func ends(_ s: String, _ p: String) -> Bool { s.utf16.reversed().starts(with: p.utf16.reversed()) }

    /// `substringBefore(d)` / `substringAfter(d)` / `substringBeforeLast(d, def)` / `substringAfterLast(d)` (căutare literală pe UTF-16).
    static func before(_ s: String, _ d: String) -> String {
        let u = Array(s.utf16), k = idx(u, Array(d.utf16))
        return k < 0 ? s : s16(u[..<k])
    }

    static func after(_ s: String, _ d: String) -> String {
        let u = Array(s.utf16), p = Array(d.utf16), k = idx(u, p)
        return k < 0 ? s : s16(u[(k + p.count)...])
    }

    static func beforeLast(_ s: String, _ d: String, _ def: String? = nil) -> String {
        let u = Array(s.utf16), k = lastIdx(u, Array(d.utf16))
        return k < 0 ? (def ?? s) : s16(u[..<k])
    }

    static func afterLast(_ s: String, _ d: String) -> String {
        let u = Array(s.utf16), p = Array(d.utf16), k = lastIdx(u, p)
        return k < 0 ? s : s16(u[(k + p.count)...])
    }

    /// `contains(sub)`, `removeSuffix`, `removePrefix` din Kotlin: căutare literală pe unități UTF-16.
    static func has(_ s: String, _ p: String) -> Bool { idx(Array(s.utf16), Array(p.utf16)) >= 0 }
    static func removeSuffix(_ s: String, _ p: String) -> String { ends(s, p) ? s16(Array(s.utf16).dropLast(p.utf16.count)) : s }
    static func removePrefix(_ s: String, _ p: String) -> String { starts(s, p) ? sub16(s, p.utf16.count) : s }

    /// `substring(from)` pe unități UTF-16.
    static func sub16(_ s: String, _ from: Int) -> String {
        let u = Array(s.utf16)
        return s16(u[min(max(from, 0), u.count)...])
    }

    /// `trimStart()` din Kotlin (spații albe Unicode ca în `Char.isWhitespace`).
    static func trimStart(_ s: String) -> String {
        let u = Array(s.utf16)
        var a = 0
        while a < u.count && KA.isWs(u[a]) { a += 1 }
        return a == 0 ? s : s16(u[a...])
    }

    static func floorDiv(_ a: Int64, _ b: Int64) -> Int64 {
        let q = a / b
        return (a % b != 0 && ((a < 0) != (b < 0))) ? q - 1 : q
    }

    static func floorMod(_ a: Int64, _ b: Int64) -> Int64 { a - floorDiv(a, b) * b }

    /// Prima linie (la „\r\n”, „\n” sau „\r”), ca `lineSequence().firstOrNull()`.
    static func firstLine(_ s: String) -> String { lines(s)[0] }
}

/// O notă de importat: titlu, corp Markdown și proprietăți deja formatate ca YAML (cheie → valoare).
struct INote {
    let title: String
    let body: String
    let props: [(String, String)]
    let folder: String?

    init(_ title: String, _ body: String, _ props: [(String, String)] = [], _ folder: String? = nil) {
        self.title = title; self.body = body; self.props = props; self.folder = folder
    }

    init(title: String, body: String, props: [(String, String)] = [], folder: String? = nil) {
        self.init(title, body, props, folder)
    }

    func text() -> String {
        let fm = props.isEmpty ? "" : "---\n" + props.map { $0.0 + ": " + $0.1 + "\n" }.joined() + "---\n"
        return fm + OT.trimC(body, "\n", start: false) + "\n"
    }
}

/// Date și ore în formele din formatele de import.
enum Iso {
    private static let reCompact = RX(#"^([0-9]{4})([0-9]{2})([0-9]{2})(?:T([0-9]{2})([0-9]{2})([0-9]{2})?)?"#)
    private static let reParse = RX(#"^([0-9]{4}-[0-9]{2}-[0-9]{2})(?:[T ]([0-9]{2}:[0-9]{2}))?"#)
    private static let reHuman = RX("^" + KU.WS + "*([A-Za-z]{3,9})\\.?" + KU.WS + "+([0-9]{1,2})(?:st|nd|rd|th)?,?" + KU.WS + "+([0-9]{4})" + KU.WS + "*$")
    private static let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]

    /// `20240115T103000Z` → `2024-01-15` / `2024-01-15T10:30`.
    static func compact(_ s: String) -> (String, String) {
        guard let m = reCompact.first(KA.trim(s)) else { return ("", "") }
        return (m[1] + "-" + m[2] + "-" + m[3], m[4].isEmpty ? "" : m[4] + ":" + m[5])
    }

    static func fromEpoch(_ sec: Int64) -> (String, String) {
        let days = Int(Int32(truncatingIfNeeded: IX.floorDiv(sec, 86400)))
        let rem = Int(IX.floorMod(sec, 86400))
        return (DateX.str(days), DateX.pad(rem / 3600, 2) + ":" + DateX.pad(rem % 3600 / 60, 2))
    }

    /// `2024-01-15T10:30:00Z` / `2024-01-15 10:30` → (zi, oră).
    static func parse(_ s: String) -> (String, String) {
        guard let m = reParse.first(KA.trim(s)) else { return ("", "") }
        return (m[1], m[2])
    }

    /// „January 18th, 2025" / „Jan 18, 2025" → `2025-01-18` (altfel nil).
    static func human(_ s: String) -> String? {
        guard let m = reHuman.first(s) else { return nil }
        guard let i = months.firstIndex(of: String(KU.lower(m[1]).prefix(3))) else { return nil }
        return m[3] + "-" + DateX.pad(i + 1, 2) + "-" + DateX.pad(Int(m[2]) ?? 0, 2)
    }
}

enum Enex {
    private static let reWs = RX(KU.WS + "+")

    static func parse(_ xml: String) -> [INote] {
        let root = Markup.parse(xml, false)
        return root.all("note").map { (n: XNode) -> INote in
            var title = KA.trim(n.child("title")?.content() ?? "")
            if title.isEmpty { title = "Untitled" }
            let md = KA.trim(HtmlMd.convert(n.child("content")?.content() ?? ""))
            var props: [(String, String)] = []
            if let c = n.child("created")?.content() { let x = Iso.compact(c); if !x.0.isEmpty { props.append(("created", x.0)) } }
            if let c = n.child("updated")?.content() { let x = Iso.compact(c); if !x.0.isEmpty { props.append(("updated", x.0)) } }
            let tags = n.children("tag").map { reWs.replace(KA.trim($0.content())) { _ in "-" } }.filter { !$0.isEmpty }
            if !tags.isEmpty { props.append(("tags", Props.list(tags))) }
            let a = n.child("note-attributes")
            if let v = a?.child("source-url")?.content() { let t = KA.trim(v); if !t.isEmpty { props.append(("source", Props.scalar(t))) } }
            if let v = a?.child("author")?.content() { let t = KA.trim(v); if !t.isEmpty { props.append(("author", Props.scalar(t))) } }
            let res = n.children("resource").count
            if res > 0 { props.append(("attachments-skipped", String(res))) }
            return INote(title, "# " + title + "\n\n" + md, props)
        }
    }
}

enum OpmlIn {
    private static let reWs = RX(KU.WS + "+")

    private static func label(_ o: XNode) -> String {
        var t0 = o.attr("text")
        if t0.isEmpty { t0 = o.attr("title") }
        let t = KA.trim(reWs.replace(t0) { _ in " " })
        var u = o.attr("htmlUrl")
        if u.isEmpty { u = o.attr("url"); if u.isEmpty { u = o.attr("xmlUrl") } }
        return u.isEmpty ? t : "[" + (t.isEmpty ? u : t) + "](" + u + ")"
    }

    private static func bullets(_ o: XNode, _ d: Int, _ b: inout String) {
        let pad = String(repeating: "  ", count: d)
        b += pad + "- " + label(o) + "\n"
        let note = KA.trim(o.attr("_note"))
        if !note.isEmpty { for l in IX.splitLF(note) { b += pad + "  " + KA.trim(l) + "\n" } }
        for k in o.children("outline") { bullets(k, d + 1, &b) }
    }

    private static func headings(_ o: XNode, _ d: Int, _ b: inout String) {
        let kids = o.children("outline")
        if !kids.isEmpty && d <= 6 {
            b += String(repeating: "#", count: d) + " " + label(o) + "\n\n"
            let note = KA.trim(o.attr("_note"))
            if !note.isEmpty { b += note + "\n\n" }
            for k in kids { headings(k, d + 1, &b) }
        } else { bullets(o, 0, &b) }
    }

    /// `list`: o notă cu liste imbricate; `headings`: niveluri → titluri; `notes`: câte o notă pentru fiecare nod de sus.
    static func parse(_ xml: String, _ mode: String) -> [INote] {
        let root = Markup.parse(xml, false)
        guard let body = root.first("body") else { return [] }
        var title = KA.trim(root.first("head")?.child("title")?.content() ?? "")
        if title.isEmpty { title = "Outline" }
        let tops = body.children("outline")
        switch mode {
        case "notes":
            return tops.map { (o: XNode) -> INote in
                var t0 = o.attr("text")
                if t0.isEmpty { t0 = o.attr("title") }
                var t = KA.trim(t0)
                if t.isEmpty { t = "Untitled" }
                var b = "# " + t + "\n\n"
                let note = KA.trim(o.attr("_note"))
                if !note.isEmpty { b += note + "\n\n" }
                for k in o.children("outline") { bullets(k, 0, &b) }
                return INote(t, b)
            }
        case "headings":
            var b = "# " + title + "\n\n"
            for o in tops { headings(o, 2, &b) }
            return [INote(title, b)]
        default:
            var b = "# " + title + "\n\n"
            for o in tops { bullets(o, 0, &b) }
            return [INote(title, b)]
        }
    }
}
