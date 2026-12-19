import Foundation

// Portul Swift al Fix.kt (1/3): Plan, ajutoare comune și reparația pentru Notion. Reparații pentru note aduse din alte aplicații:
// nume, legături, proprietăți și sintaxă specifică. Textul se desparte la „\n” cu IX.splitLF („\r” rămâne în linii, ca în Kotlin).

enum Fix {
    /// `rename`: mutări de fișiere; `write`: texte noi (la calea de după mutare).
    struct Plan {
        let rename: [(String, String)]
        let write: [(String, String)]

        init(_ rename: [(String, String)], _ write: [(String, String)]) { self.rename = rename; self.write = write }
        init(rename: [(String, String)], write: [(String, String)]) { self.rename = rename; self.write = write }
    }

    static let rxWs = RX(KU.WS + "+")

    static func fences(_ lines: [String], _ f: (String) -> String) -> [String] {
        var fence = false
        return lines.map { l in
            let t = IX.trimStart(l)
            if IX.starts(t, "```") || IX.starts(t, "~~~") { fence.toggle(); return l }
            return fence ? l : f(l)
        }
    }

    /// `String(b, i + 1, 2, US_ASCII).toIntOrNull(16)`: două cifre hex, dar și „+f” / „-f” (Kotlin acceptă semnul).
    private static func hex2(_ a: UInt8, _ b: UInt8) -> Int? {
        func dv(_ c: UInt8) -> Int? {
            switch c {
            case 48...57: return Int(c) - 48
            case 65...70: return Int(c) - 55
            case 97...102: return Int(c) - 87
            default: return nil
            }
        }
        if let x = dv(a), let y = dv(b) { return x * 16 + y }
        if a == 43, let y = dv(b) { return y }
        if a == 45, let y = dv(b) { return -y }
        return nil
    }

    static func percentDecode(_ s: String) -> String {
        let b = Array(s.utf8)
        var out: [UInt8] = []
        var i = 0
        while i < b.count {
            if b[i] == 37 && i + 2 < b.count, let h = hex2(b[i + 1], b[i + 2]) {
                out.append(UInt8(truncatingIfNeeded: h))
                i += 3
                continue
            }
            out.append(b[i])
            i += 1
        }
        return javaUtf8(out)
    }

    /// `String(bytes, UTF_8)` din Java: un surogat codificat `ED A0..BF [80..BF]` dă UN singur U+FFFD (Swift/Unicode ar da 2–3); restul coincide.
    private static func javaUtf8(_ b: [UInt8]) -> String {
        var o: [UInt8] = []
        var i = 0
        while i < b.count {
            if b[i] == 0xED && i + 1 < b.count && b[i + 1] >= 0xA0 && b[i + 1] <= 0xBF {
                o += [0xEF, 0xBF, 0xBD]
                i += 2
                if i < b.count && b[i] >= 0x80 && b[i] <= 0xBF { i += 1 }
            } else {
                o.append(b[i])
                i += 1
            }
        }
        return String(decoding: o, as: UTF8.self)
    }

    static func normalize(_ p: String) -> String {
        var st: [String] = []
        for s in IX.split(p, "/") {
            switch s {
            case "", ".": break
            case "..": if !st.isEmpty { st.removeLast() }
            default: st.append(s)
            }
        }
        return st.joined(separator: "/")
    }

    static func slugTag(_ s: String) -> String { rxWs.replace(KA.trim(s)) { _ in "-" } }

    // ---------------- Notion ----------------

    private static let notionId = RX(KU.WS + #"[0-9a-f]{32}(?=\.[A-Za-z0-9]+$|$)"#)
    private static let reTime = RX(KU.WS + "+[0-9]{1,2}:[0-9]{2}" + KU.WS + "*(?:[AP]M)?(?:" + KU.WS + "*\\(" + IX.DOT + "*\\))?$", [.caseInsensitive])
    private static let reMdLink = RX(#"\[([^\]]*)\]\(([^)]+)\)"#)
    private static let reProp = RX("^([A-Za-z][^:\\n]{0,40}):" + KU.WS + "+(" + KU.NWS + IX.DOT + "*)$")
    private static let reAside = RX("(?s)<aside>" + KU.WS + "*(.*?)" + KU.WS + "*</aside>")
    private static let reLink = RX(#"(?<!!)\[([^\]\n]*)\]\(([^)\n]+\.md)\)"#)
    private static let notionKeys: Set<String> = ["created", "created time", "last edited time", "last edited", "tags", "status", "date", "owner", "assign", "person", "type", "priority", "created by", "last edited by", "category", "url", "email", "phone"]

    static func notionPath(_ p: String) -> String { IX.split(p, "/").map { KA.trim(notionId.replace($0) { _ in "" }) }.joined(separator: "/") }

    private static func notionValue(_ key: String, _ raw: String, _ props: inout [(String, String)]) {
        let k = rxWs.replace(KU.lower(KA.trim(key))) { _ in "-" }
        let v = KA.trim(raw)
        let range = IX.split(v, "→").map { KA.trim($0) }
        func date(_ s: String) -> String? { Iso.human(KA.trim(reTime.replace(s) { _ in "" })) }
        if let d1 = date(range[0]) {
            props.append((k, d1))
            if range.count > 1, let d2 = date(range[1]) { props.append((k + "-end", d2)) }
            return
        }
        if IX.has(v, "](") && IX.has(v, ".md)") {
            let names: [String] = reMdLink.all(v).map { g in "[[" + KA.trim(Md.baseName(notionPath(IX.afterLast(percentDecode(g[2]), "/")))) + "]]" }
            if !names.isEmpty {
                props.append((k, names.count == 1 ? Props.scalar(names[0]) : Props.list(names)))
                return
            }
        }
        if k == "tags" || k == "labels" || k == "categories" {
            props.append((k, Props.list(IX.split(v, ",").map { slugTag($0) }.filter { !$0.isEmpty })))
            return
        }
        props.append((k, Props.scalar(v)))
    }

    private static func notionProps(_ text: String) -> String {
        let lines = IX.splitLF(text)
        var i = 0
        while i < lines.count && KA.blank(lines[i]) { i += 1 }
        if i >= lines.count || !IX.starts(lines[i], "# ") { return text }
        var j = i + 1
        while j < lines.count && KA.blank(lines[j]) && j < i + 3 { j += 1 }
        var got: [(String, String)] = []
        let start = j
        while j < lines.count {
            guard let m = reProp.full(lines[j]) else { break }
            got.append((m[1], m[2]))
            j += 1
        }
        if got.isEmpty || (j < lines.count && !KA.blank(lines[j])) { return text }
        if got.count < 2 && !notionKeys.contains(KU.lower(got[0].0)) { return text }
        var props: [(String, String)] = []
        for (k, v) in got { notionValue(k, v, &props) }
        let rest = lines[0..<start].joined(separator: "\n") + "\n" + OT.trimC(lines[j...].joined(separator: "\n"), "\n", end: false)
        return "---\n" + props.map { $0.0 + ": " + $0.1 + "\n" }.joined() + "---\n" + rest
    }

    private static func notionAside(_ text: String) -> String {
        reAside.replace(text) { m in
            "> [!note]\n" + IX.splitLF(m[1]).map { KA.blank($0) ? ">" : "> " + $0 }.joined(separator: "\n") + "\n"
        }
    }

    static func notion(_ v: Vault, _ paths: [String]) -> Plan {
        let given = Set(paths)
        var taken = Set<String>()
        for p in v.paths where !given.contains(p) { taken.insert(KU.lower(p)) }
        var map = OMap()
        for p in paths.sorted(by: { OT.less($0, $1) }) {
            var np = notionPath(p)
            if taken.contains(KU.lower(np)) {
                let b = IX.removeSuffix(np, ".md")
                var i = 2
                while taken.contains(KU.lower(b + " " + String(i) + ".md")) { i += 1 }
                np = b + " " + String(i) + ".md"
            }
            taken.insert(KU.lower(np))
            map[p] = np
        }
        var byLower: [String: String] = [:]
        for (p, np) in map.pairs { byLower[KU.lower(p)] = np }
        var ren: [(String, String)] = []
        var wr: [(String, String)] = []
        for (p, np) in map.pairs {
            guard var t = v.text(p) else { continue }
            let o = t
            t = reLink.replace(t) { m in
                let href = percentDecode(m[2])
                if IX.has(href, "://") { return m[0] }
                let dir = IX.beforeLast(p, "/", "")
                let tgt = normalize(dir.isEmpty ? href : dir + "/" + href)
                guard let to = byLower[KU.lower(tgt)] else { return m[0] }
                let name = Md.baseName(to)
                let label = KA.trim(m[1])
                return "[[" + name + ((label.isEmpty || label == name) ? "" : "|" + label) + "]]"
            }
            t = notionAside(notionProps(t))
            if np != p { ren.append((p, np)) }
            if t != o { wr.append((np, t)) }
        }
        return Plan(ren, wr)
    }
}
