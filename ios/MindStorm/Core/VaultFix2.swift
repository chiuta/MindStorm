import Foundation

// Portul Swift al Fix.kt (2/3): Roam și Logseq (sintaxă în text). Expresiile regulate din Kotlin (\s, \d, \w, `.` Java) sunt scrise explicit.

extension Fix {
    private static let reDateLink = RX(#"(#?)\[\[([A-Za-z]{3,9}\.? [0-9]{1,2}(?:st|nd|rd|th)?, [0-9]{4})\]\]"#)
    private static let reHashTag = RX(#"#\[\[([^\]\n]+)\]\]"#)
    private static let reRoamTodo = RX(#"\{\{\[\[TODO\]\]\}\}"# + KU.WS + #"*|\{\{TODO\}\}"# + KU.WS + "*")
    private static let reRoamDone = RX(#"\{\{\[\[DONE\]\]\}\}"# + KU.WS + #"*|\{\{DONE\}\}"# + KU.WS + "*")
    private static let reRoamEmbedBlock = RX(#"\{\{\[\[embed\]\]:"# + KU.WS + #"*\(\(([^)]+)\)\)\}\}|\{\{embed:"# + KU.WS + #"*\(\(([^)]+)\)\)\}\}"#)
    private static let reRoamEmbedPage = RX(#"\{\{(?:\[\[embed\]\]|embed):"# + KU.WS + #"*\[\[([^\]]+)\]\]"# + KU.WS + #"*\}\}"#)
    private static let reRoamHl = RX(#"\^\^([^\^\n]+)\^\^"#)
    private static let reRoamIt = RX(#"(?<![_A-Za-z0-9])__([^_\n]+)__(?![_A-Za-z0-9])"#)
    private static let reRoamAlias = RX(#"\[([^\]\n]+)\]\(\[\[([^\]]+)\]\]\)"#)

    private static func dateLinks(_ t: String) -> String {
        reDateLink.replace(t) { m in Iso.human(m[2]).map { "[[" + $0 + "]]" } ?? m[0] }
    }

    private static func hashTags(_ t: String) -> String { reHashTag.replace(t) { "#" + slugTag($0[1]) } }

    static func roam(_ text: String, _ dates: Bool = true) -> String {
        let lines = fences(IX.splitLF(text)) { l0 in
            var l = l0
            l = reRoamTodo.replace(l) { _ in "[ ] " }
            l = reRoamDone.replace(l) { _ in "[x] " }
            l = reRoamEmbedBlock.replace(l) { "((" + ($0[1].isEmpty ? $0[2] : $0[1]) + "))" }
            l = reRoamEmbedPage.replace(l) { "![[" + $0[1] + "]]" }
            l = reRoamHl.replace(l) { "==" + $0[1] + "==" }
            l = reRoamIt.replace(l) { "*" + $0[1] + "*" }
            l = reRoamAlias.replace(l) { "[[" + $0[2] + "|" + $0[1] + "]]" }
            if dates { l = dateLinks(l) }
            return hashTags(l)
        }
        return lines.joined(separator: "\n")
    }

    // ---------------- Logseq ----------------

    private static let reLogProp = RX("^([A-Za-z0-9_\\-]+)::" + KU.WS + "?(" + IX.DOT + "*)$")
    private static let reLogFirst = RX("^-" + KU.WS + "+([A-Za-z0-9_\\-]+)::" + KU.WS + "?(" + IX.DOT + "*)$")
    private static let reLogNext = RX("^" + KU.WS + "+[A-Za-z0-9_\\-]+::")
    private static let reLogMore = RX("^" + KU.WS + "+([A-Za-z0-9_\\-]+)::" + KU.WS + "?(" + IX.DOT + "*)$")
    private static let reItems = RX(#"\[\[[^\]]*\]\]|[^,]+"#)

    private static func logseqProps(_ lines: inout [String]) -> [(String, String)] {
        var got: [(String, String)] = []
        var i = 0
        while i < lines.count && KA.blank(lines[i]) { i += 1 }
        let first: [String]? = i < lines.count ? reLogFirst.full(KA.trim(lines[i])) : nil
        if let f = first, i + 1 >= lines.count || reLogNext.test(lines[i + 1]) {
            got.append((f[1], f[2]))
            var j = i + 1
            while j < lines.count {
                guard let m = reLogMore.full(lines[j]) else { break }
                got.append((m[1], m[2]))
                j += 1
            }
            lines.removeSubrange(i..<j)
            return got
        }
        var j = i
        while j < lines.count {
            guard let m = reLogProp.full(KA.trim(lines[j])) else { break }
            if IX.starts(IX.trimStart(lines[j]), "-") { break }
            got.append((m[1], m[2]))
            j += 1
        }
        lines.removeSubrange(i..<j)
        return got
    }

    private static func items(_ v: String) -> [String] {
        reItems.all(v).map { g in OT.trimC(KA.trim(IX.removeSuffix(IX.removePrefix(KA.trim(g[0]), "[["), "]]")), "#") }.filter { !$0.isEmpty }
    }

    private static func logseqFront(_ props: [(String, String)]) -> String {
        if props.isEmpty { return "" }
        var b = "---\n"
        for (k0, v) in props {
            let k = KU.lower(k0)
            switch k {
            case "tags": b += "tags: " + Props.list(items(v).map { slugTag($0) }.filter { !$0.isEmpty }) + "\n"
            case "alias": b += "aliases: " + Props.list(items(v)) + "\n"
            default: b += k + ": " + Props.scalar(KA.trim(v)) + "\n"
            }
        }
        return b + "---\n"
    }

    private static let blockKinds = "(QUOTE|SRC|NOTE|TIP|WARNING|IMPORTANT|CAUTION)"
    private static let reBegin = RX("^([-*+]" + KU.WS + "+)?#\\+BEGIN_" + blockKinds + KU.WS + "*(" + KU.NWS + "*)$", [.caseInsensitive])
    private static let reEnd = RX("^#\\+END_" + blockKinds + "$", [.caseInsensitive])
    private static let reSched = RX("^(SCHEDULED|DEADLINE):" + KU.WS + "*<([0-9]{4}-[0-9]{2}-[0-9]{2})[^>]*>" + KU.WS + "*$")
    private static let reId = RX("^id::" + KU.WS + "*([0-9a-fA-F\\-]{36})" + KU.WS + "*$")
    private static let reCollapsed = RX("^collapsed::" + KU.WS + "*(true|false)" + KU.WS + "*$")
    private static let reTodoKw = RX("^(" + KU.WS + "*[-*+]" + KU.WS + "+)(TODO|DOING|NOW|LATER|DONE|CANCELED|CANCELLED|WAITING|IN-PROGRESS)" + KU.WS + "+(" + IX.DOT + "*)$")
    private static let rePriTag = RX(#"\[#([ABC])\]"# + KU.WS + "*")
    private static let reEmbedPage = RX(#"\{\{embed"# + KU.WS + #"+\[\[([^\]]+)\]\]"# + KU.WS + #"*\}\}"#)
    private static let reEmbedBlock = RX(#"\{\{embed"# + KU.WS + #"+\(\(([^)]+)\)\)"# + KU.WS + #"*\}\}"#)
    private static let reLogDay = RX(#"^([0-9]{4})_([0-9]{2})_([0-9]{2})(\.md)$"#)

    /// Primul `rx` din `s`: (grupul 1, `s` fără potrivire) — ca `find` + `removeRange(range)`.
    private static func cutFirst(_ rx: RX, _ s: String) -> (String, String)? {
        let ns = s as NSString
        guard let m = rx.re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let g = m.range(at: 1)
        return (g.location == NSNotFound ? "" : ns.substring(with: g), ns.replacingCharacters(in: m.range, with: ""))
    }

    static func logseq(_ text: String, _ dates: Bool = true) -> String {
        var src = IX.splitLF(KU.lit(text, "\r\n", "\n"))
        let front = logseqFront(logseqProps(&src))
        var out: [String] = []
        var fence = false
        var logbook = false
        var block = ""
        var bullet = ""
        var bulletInd = ""
        for l0 in src {
            let tl = IX.trimStart(l0)
            if IX.starts(tl, "```") || IX.starts(tl, "~~~") { fence.toggle() }
            if fence || IX.starts(tl, "```") { out.append(l0); continue }
            if IX.starts(tl, ":LOGBOOK:") { logbook = true; continue }
            if logbook { if IX.starts(tl, ":END:") { logbook = false }; continue }
            let ind = String(decoding: Array(l0.utf16).dropLast(tl.utf16.count), as: UTF16.self)
            if let bm = reBegin.full(tl) {
                block = bm[2].uppercased()
                bullet = bm[1]
                bulletInd = ind
                switch block {
                case "QUOTE": if bullet.isEmpty { out.append("") }
                case "SRC": out.append(ind + bullet + "```" + bm[3])
                default: out.append(ind + bullet + "> [!" + KU.lower(block) + "]")
                }
                continue
            }
            if reEnd.full(tl) != nil {
                out.append(block == "SRC" ? ind + (bullet.isEmpty ? "" : String(repeating: " ", count: bullet.utf16.count)) + "```" : "")
                block = ""
                bullet = ""
                continue
            }
            if block == "SRC" { out.append(l0); continue }
            if !block.isEmpty {
                if block == "QUOTE" && !bullet.isEmpty { out.append(bulletInd + bullet + "> " + tl); bullet = "" } else { out.append(ind + "> " + tl) }
                continue
            }
            if let sd = reSched.full(tl), !out.isEmpty {
                out[out.count - 1] += (sd[1] == "SCHEDULED" ? " ⏳ " : " 📅 ") + sd[2]
                continue
            }
            if let idm = reId.full(tl) {
                if !out.isEmpty { out[out.count - 1] = KA.trimEnd(out[out.count - 1]) + " ^" + idm[1] }
                continue
            }
            if reCollapsed.full(tl) != nil { continue }
            var l = l0
            if let tm = reTodoKw.full(l) {
                let box: String
                switch tm[2] {
                case "DONE": box = "[x]"
                case "DOING", "NOW", "IN-PROGRESS": box = "[/]"
                case "CANCELED", "CANCELLED": box = "[-]"
                default: box = "[ ]"
                }
                var rest = tm[3]
                var emoji = ""
                if let (pri, cut) = cutFirst(rePriTag, rest) {
                    emoji = pri == "A" ? " ⏫" : (pri == "B" ? " 🔼" : " 🔽")
                    rest = KA.trim(cut)
                }
                l = tm[1] + box + " " + rest + emoji
            }
            l = reEmbedPage.replace(l) { "![[" + $0[1] + "]]" }
            l = reEmbedBlock.replace(l) { "![[#^" + $0[1] + "]]" }
            if dates { l = dateLinks(l) }
            out.append(hashTags(l))
        }
        return front + out.joined(separator: "\n")
    }

    /// `2025_01_18.md` → `2025-01-18.md`; `a___b.md` → `a/b.md`.
    static func logseqPath(_ p: String) -> String {
        var q = IX.split(p, "/").map { reLogDay.replace($0) { m in m[1] + "-" + m[2] + "-" + m[3] + m[4] } }.joined(separator: "/")
        let base = IX.afterLast(q, "/")
        let dir = IX.beforeLast(q, "/", "")
        if IX.has(base, "___") { q = (dir.isEmpty ? "" : dir + "/") + KU.lit(base, "___", "/") }
        return q
    }
}
