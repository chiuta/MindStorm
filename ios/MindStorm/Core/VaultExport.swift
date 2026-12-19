import Foundation

// Portul Swift al Export.kt: exporturi care lucrează direct pe text (JSON, Markdown standard, compilarea unui manuscris).

extension Md {
    /// Titlul unei note: primul H1 sau numele fișierului (din Md.kt; lipsea din VaultMd.swift).
    static func titleOf(_ path: String, _ text: String) -> String {
        Md.parse(text).headings.first(where: { $0.level == 1 })?.text ?? baseName(path)
    }
}

enum Export {
    static func jstr(_ s: String) -> String {
        var b = "\""
        for u in s.unicodeScalars {
            switch u {
            case "\"": b += "\\\""
            case "\\": b += "\\\\"
            case "\n": b += "\\n"
            case "\r": b += "\\r"
            case "\t": b += "\\t"
            default:
                if u.value < 32 {
                    let h = String(u.value, radix: 16)
                    b += "\\u" + String(repeating: "0", count: 4 - h.count) + h
                } else { b.unicodeScalars.append(u) }
            }
        }
        return b + "\""
    }

    /// `Double.toString()` din Java: zecimal între 1e-3 și 1e7, altfel notația „d.dddE±n”.
    static func javaDouble(_ x: Double) -> String {
        if x.isNaN { return "NaN" }
        if x.isInfinite { return x < 0 ? "-Infinity" : "Infinity" }
        if x == 0 { return x.sign == .minus ? "-0.0" : "0.0" }
        let d = "\(abs(x))"
        var mant = d
        var exp = 0
        if let e = d.firstIndex(where: { $0 == "e" || $0 == "E" }) {
            mant = String(d[..<e])
            exp = Int(d[d.index(after: e)...]) ?? 0
        }
        let intLen = mant.firstIndex(of: ".").map { mant.distance(from: mant.startIndex, to: $0) } ?? mant.count
        var digits = Array(mant.filter { $0 != "." })
        var lead = 0
        while lead < digits.count - 1 && digits[lead] == "0" { lead += 1 }
        digits.removeFirst(lead)
        while digits.count > 1 && digits.last == "0" { digits.removeLast() }
        var e10 = intLen - 1 - lead + exp
        if digits.count == 1 {
            // Java ≥ 19: când forma cea mai scurtă are o singură cifră, se alege zecimalul cu 2 cifre cel mai apropiat de valoare
            // (contează doar la subnormale: 5e-324 → 4.9E-324); printf rotunjește corect valoarea binară exactă.
            let f = String(format: "%.1e", abs(x))
            if let ei = f.firstIndex(of: "e"), let ex = Int(f[f.index(after: ei)...]) {
                digits = Array(f[..<ei].filter { $0 != "." })
                if digits.count == 2 && digits[1] == "0" { digits.removeLast() }
                e10 = ex
            }
        }
        let sign = x < 0 ? "-" : ""
        if e10 >= -3 && e10 < 7 {
            if e10 >= 0 {
                let ip = String(digits.prefix(e10 + 1)) + String(repeating: "0", count: max(0, e10 + 1 - digits.count))
                let fp = digits.count > e10 + 1 ? String(digits[(e10 + 1)...]) : "0"
                return sign + ip + "." + fp
            }
            return sign + "0." + String(repeating: "0", count: -e10 - 1) + String(digits)
        }
        let fp = digits.count > 1 ? String(digits[1...]) : "0"
        return sign + String(digits[0]) + "." + fp + "E" + String(e10)
    }

    private static func jpv(_ v: PV) -> String {
        switch v {
        case .s(let s): return jstr(s)
        case .b(let b): return b ? "true" : "false"
        case .n(let x): return (x == x.rounded(.down) && abs(x) < 1e15) ? String(Int64(x)) : javaDouble(x)
        case .l(let a): return "[" + a.map { jpv($0) }.joined(separator: ",") + "]"
        }
    }

    private static let reItemA = RX("^" + KU.WS + "+-" + KU.WS + "+(.*)$")
    private static let reItemB = RX("^-" + KU.WS + "+(.*)$")

    /// Ordinea cheilor din frontmatter (în Kotlin proprietățile sunt un LinkedHashMap; în Swift dicționarul nu păstrează ordinea).
    private static func propOrder(_ text: String) -> [String] {
        let ls = MDK.split(text)
        let start = MDK.bodyStart(ls)
        if start < 2 { return [] }
        var order: [String] = []
        var key: String? = nil
        for raw in ls[1..<(start - 1)] {
            if MDK.isBlank(raw) || MDK.sw(MDK.trimStart(raw), "#") { continue }
            if key != nil && (reItemA.full(raw) != nil || reItemB.full(raw) != nil) { continue }
            let a = MDK.u(raw)
            guard let i = a.firstIndex(of: 58), i > 0 else { continue }
            let k = MDK.trim(MDK.str(a[0..<i]))
            key = k
            if !order.contains(k) { order.append(k) }
        }
        return order
    }

    private static func words(_ s: String) -> Int {
        var n = 0
        var inWord = false
        for u in s.utf16 {
            let ws = u == 32 || (u >= 9 && u <= 13)
            if ws { inWord = false } else if !inWord { inWord = true; n += 1 }
        }
        return n
    }

    /// Notele alese ca JSON: cale, titlu, etichete, proprietăți, legături, cuvinte și (opțional) textul.
    static func json(_ v: Vault, _ paths: [String], _ withText: Bool) -> String {
        var items: [String] = []
        for p in paths {
            let text = v.text(p) ?? ""
            let info = v.info(p) ?? Md.parse(text)
            var f: [(String, String)] = []
            f.append(("path", jstr(p)))
            f.append(("title", jstr(Md.baseName(p))))
            f.append(("tags", "[" + info.tags.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) }.map { jstr($0) }.joined(separator: ",") + "]"))
            var keys = propOrder(text).filter { info.props[$0] != nil }
            keys += info.props.keys.filter { !keys.contains($0) }.sorted()
            f.append(("properties", "{" + keys.map { jstr($0) + ":" + jpv(info.props[$0]!) }.joined(separator: ",") + "}"))
            var seen = Set<[UInt16]>()
            var links: [String] = []
            for l in info.links where !l.embed { if seen.insert(Array(l.target.utf16)).inserted { links.append(l.target) } }
            f.append(("links", "[" + links.map { jstr($0) }.joined(separator: ",") + "]"))
            f.append(("tasks", String(info.tasks.count)))
            f.append(("words", String(words(MDK.body(text)))))
            if withText { f.append(("text", jstr(text))) }
            items.append("{" + f.map { jstr($0.0) + ":" + $0.1 }.joined(separator: ",") + "}")
        }
        return "[\n" + items.joined(separator: ",\n") + "\n]\n"
    }

    private static func mapOutside(_ lines: [String], _ f: (String) -> String) -> [String] {
        var fence = false
        return lines.map { l in
            let t = MDK.trimStart(l)
            if MDK.sw(t, "```") || MDK.sw(t, "~~~") { fence.toggle(); return l }
            return fence ? l : f(l)
        }
    }

    private static func enc(_ s: String) -> String { KU.lit(s, " ", "%20") }

    private static let reBlockId = RX(KU.WS + #"\^[A-Za-z0-9\-]+"# + KU.WS + "*$")
    private static let reCallout = RX("^(" + KU.WS + "*>" + KU.WS + #"*)\[!([A-Za-z0-9_-]+)\][+-]?"# + KU.WS + "*(.*)$")
    private static let reEmbed = RX(#"!\[\[([^\]|#^\n]+)(?:[#^][^\]|\n]*)?(?:\|([^\]\n]*))?\]\]"#)
    private static let reMark = RX(#"==([^=\n]+)=="#)
    private static let stdImg: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "svg", "bmp"]

    /// Markdown pur (CommonMark + GFM): legături obișnuite, callout-uri ca citate, evidențieri ca `<mark>`, fără comentarii și id-uri de bloc.
    static func standard(_ text: String, _ keepProps: Bool) -> String {
        let start = MDK.bodyStart(MDK.split(text))
        let src = MDK.split(MDK.crlf(text))
        let head = (keepProps && start > 0) ? src[0..<min(start, src.count)].joined(separator: "\n") + "\n" : ""
        let body = MdDoc.stripComments(Array(src.dropFirst(start)))
        let out = mapOutside(body) { l0 in
            var l = reBlockId.replace(l0) { _ in "" }
            l = reCallout.replace(l) { m in m[1] + "**" + (MDK.isBlank(m[3]) ? MDK.capitalized(m[2]) : m[3]) + "**" }
            l = reEmbed.replace(l) { m in
                let t = MDK.trim(m[1])
                if stdImg.contains(KU.lower(MDK.afterLast(t, 46))) { return "![" + (m[2].isEmpty ? MDK.beforeLast(t, 46) : m[2]) + "](" + enc(t) + ")" }
                return "[" + t + "](" + enc(t) + ".md)"
            }
            l = Fmt.wikiToMd(l)
            return reMark.replace(l) { m in "<mark>" + m[1] + "</mark>" }
        }
        return head + MDK.trimSet(out.joined(separator: "\n"), "\n", start: false) + "\n"
    }

    private static let reHeadLine = RX("^(#{1,6})(" + KU.WS + "+.*)$")

    private static func shiftHeads(_ t: String, _ d: Int) -> String {
        if d == 0 { return t }
        return mapOutside(MDK.split(t)) { l in
            guard let g = reHeadLine.full(l) else { return l }
            return String(repeating: "#", count: min(6, max(1, g[1].utf16.count + d))) + g[2]
        }.joined(separator: "\n")
    }

    /// Notele legate din `index`, în ordine, lipite într-un singur text.
    static func compile(_ v: Vault, _ index: String, _ titles: Bool, _ shift: Int, _ sep: String, _ today: String) -> ([String], String) {
        var order: [String] = []
        for l in Md.parse(v.text(index) ?? "").links {
            if l.embed { continue }
            if let p = v.resolve(l.target, from: index), p != index, !order.contains(p) { order.append(p) }
        }
        let sepText: String
        switch sep {
        case "rule": sepText = "\n\n---\n\n"
        case "pagebreak": sepText = "\n\n<div style=\"page-break-after: always\"></div>\n\n"
        default: sepText = "\n\n"
        }
        let parts: [String] = order.map { p in
            var t = MDK.trimSet(MDK.body(v.text(p) ?? ""), "\n")
            let first = MDK.split(t).first(where: { !MDK.isBlank($0) }) ?? ""
            if titles && !MDK.sw(first, "# ") { t = "# " + Md.baseName(p) + "\n\n" + t }
            return MDK.trimSet(shiftHeads(t, shift), "\n")
        }
        let title = Md.titleOf(index, v.text(index) ?? "")
        let text = "---\ncompiled: " + today + "\nsources: " + String(order.count) + "\n---\n# " + title + "\n\n" + parts.joined(separator: sepText) + "\n"
        return (order, text)
    }
}
