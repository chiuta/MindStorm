import Foundation

// Portul Swift al HtmlMd.kt: HTML (sau XHTML din ENEX) → Markdown. Tolerant; ce nu se poate reprezenta se omite, nu se strică.

enum HtmlMd {
    private static let SKIP: Set<String> = ["script", "style", "head", "title", "noscript", "template", "svg", "iframe", "form", "button", "select", "nav", "footer", "aside"]
    private static let BLOCK: Set<String> = ["p", "div", "section", "article", "header", "main", "h1", "h2", "h3", "h4", "h5", "h6", "ul", "ol", "li", "blockquote", "pre", "table", "hr", "dl", "dt", "dd", "figure", "figcaption", "tr", "en-note", "body", "html", "center", "address", "details", "summary"]

    private static let reWs = RX(KU.WS + "+")
    private static let reTrailWs = RX(#"[ \t]+\n"#)
    private static let reNl3 = RX(#"\n{3,}"#)
    private static let reTodoGap = RX(#"(?m)^(- \[[ x]\] [^\n]*)\n\n(?=- \[[ x]\] )"#)
    private static let reUnder = RX(#"(?<![A-Za-z0-9])_|_(?![A-Za-z0-9])"#)
    private static let reSp = RX(#"[ \t]+"#)
    private static let reNlSp = RX(#" ?\n ?"#)
    private static let reHash = RX(#"^#"#)
    private static let reRun = RX(#"[\r\n\t ]+"#)
    private static let reMulti = RX(#" {2,}"#)
    private static let reLang = RX(#"(?:language|lang)-([A-Za-z0-9+#_-]+)"#)
    private static let reCellNl = RX(KU.WS + "*\n" + KU.WS + "*")

    /// Ce se află în `<title>` (sau primul `<h1>`), pentru titlul notei.
    static func title(_ html: String) -> String {
        let r = Markup.parse(html, true)
        let t = KA.trim(r.first("title")?.content() ?? "")
        let u = t.isEmpty ? KA.trim(r.first("h1")?.content() ?? "") : t
        return reWs.replace(u) { _ in " " }
    }

    static func convert(_ html: String, _ keepNav: Bool = false) -> String {
        let root = Markup.parse(html, true)
        let skip: Set<String> = keepNav ? SKIP.subtracting(["nav", "footer", "aside"]) : SKIP
        var md = blocks(root.kids, skip, 0).joined(separator: "\n\n")
        md = reTrailWs.replace(md) { _ in "\n" }
        md = reNl3.replace(md) { _ in "\n\n" }
        md = reTodoGap.replace(md) { g in g[1] + "\n" }
        return KA.trim(md) + "\n"
    }

    private static func esc(_ s: String) -> String {
        var t = KU.lit(s, "\\", "\\\\")
        t = KU.lit(t, "*", "\\*")
        t = KU.lit(t, "`", "\\`")
        t = KU.lit(t, "[", "\\[")
        t = KU.lit(t, "]", "\\]")
        return reUnder.replace(t) { _ in "\\_" }
    }

    private static func isBlock(_ n: XNode) -> Bool { !n.isText && BLOCK.contains(n.name) }

    /// Conținutul unui element ca bloc-uri Markdown separate prin linie goală.
    private static func blocks(_ kids: [XNode], _ skip: Set<String>, _ depth: Int) -> [String] {
        var out: [String] = []
        var run = ""
        func flush() {
            var t = reSp.replace(run) { _ in " " }
            t = reNlSp.replace(t) { _ in "\n" }
            t = KA.trim(t)
            if !t.isEmpty { out.append(reHash.replace(t) { _ in "\\#" }) }
            run = ""
        }
        for k in kids {
            if k.isText { run += esc(reRun.replace(k.text) { _ in " " }); continue }
            if skip.contains(k.name) { continue }
            if !isBlock(k) { run += inline(k, skip); continue }
            flush()
            out.append(contentsOf: block(k, skip, depth))
        }
        flush()
        return out
    }

    private static func block(_ n: XNode, _ skip: Set<String>, _ depth: Int) -> [String] {
        switch n.name {
        case "h1", "h2", "h3", "h4", "h5", "h6":
            let t = KA.trim(reWs.replace(inlineAll(n.kids, skip)) { _ in " " })
            if t.isEmpty { return [] }
            return [String(repeating: "#", count: Int(Array(n.name.utf8)[1]) - 48) + " " + t]
        case "ul", "ol":
            return [list(n, skip, depth)].filter { !KA.blank($0) }
        case "blockquote":
            let inner = blocks(n.kids, skip, depth).joined(separator: "\n\n")
            if KA.blank(inner) { return [] }
            return [IX.splitLF(inner).map { $0.isEmpty ? ">" : "> " + $0 }.joined(separator: "\n")]
        case "pre":
            let code = n.first("code")
            let cls = code?.attr("class") ?? n.attr("class")
            let lang = reLang.first(cls)?[1] ?? ""
            let body = OT.trimC(rawText(n), "\n", start: false)
            return ["```" + lang + "\n" + body + "\n```"]
        case "hr": return ["---"]
        case "table": return table(n, skip)
        case "dt": return ["**" + KA.trim(inlineAll(n.kids, skip)) + "**"]
        default: return blocks(n.kids, skip, depth)
        }
    }

    private static func rawText(_ n: XNode) -> String {
        if n.isText { return n.text }
        if n.name == "br" { return "\n" }
        var b = ""
        for k in n.kids { b += rawText(k) }
        return b
    }

    private static func list(_ n: XNode, _ skip: Set<String>, _ depth: Int) -> String {
        let ordered = n.name == "ol"
        var idx = OT.int(n.attr("start")) ?? 1
        var lines: [String] = []
        for li in n.kids {
            if li.isText || li.name != "li" {
                if !li.isText && (li.name == "ul" || li.name == "ol") {
                    lines.append(IX.splitLF(list(li, skip, depth + 1)).map { "  " + $0 }.joined(separator: "\n"))
                }
                continue
            }
            var task = ""
            if let box = li.first("input"), box.attr("type") == "checkbox" { task = box.has("checked") ? "[x] " : "[ ] " }
            if let todo = li.first("en-todo") { task = todo.attr("checked") == "true" ? "[x] " : "[ ] " }
            let parts = blocks(li.kids.filter { !($0.name == "input" && $0.attr("type") == "checkbox") && $0.name != "en-todo" }, skip, depth + 1)
            var marker = "- "
            if ordered { marker = String(idx) + ". "; idx += 1 }
            let pad = String(repeating: " ", count: marker.utf16.count)
            if parts.isEmpty {
                if !task.isEmpty { lines.append(marker + KA.trim(task)) }
                continue
            }
            let first = IX.splitLF(parts[0])
            lines.append(marker + task + first[0])
            for l in first.dropFirst() { lines.append(l.isEmpty ? "" : pad + l) }
            for p in parts.dropFirst() { for l in IX.splitLF(p) { lines.append(l.isEmpty ? "" : pad + l) } }
        }
        return lines.joined(separator: "\n")
    }

    private static func cell(_ n: XNode, _ skip: Set<String>) -> String {
        KA.trim(KU.lit(reCellNl.replace(inlineAll(n.kids, skip)) { _ in " " }, "|", "\\|"))
    }

    private static func table(_ n: XNode, _ skip: Set<String>) -> [String] {
        var rows: [[String]] = []
        for tr in n.all("tr") {
            let r = tr.kids.filter { $0.name == "td" || $0.name == "th" }.map { cell($0, skip) }
            if !r.isEmpty { rows.append(r) }
        }
        if rows.isEmpty { return [] }
        let w = rows.map { $0.count }.max() ?? 0
        func line(_ r: [String]) -> String { "| " + (r + [String](repeating: "", count: w - r.count)).joined(separator: " | ") + " |" }
        var lines = [line(rows[0]), "|" + String(repeating: " --- |", count: w)]
        for r in rows.dropFirst() { lines.append(line(r)) }
        return [lines.joined(separator: "\n")]
    }

    private static func inlineAll(_ kids: [XNode], _ skip: Set<String>) -> String {
        var b = ""
        for k in kids {
            if k.isText { b += esc(reRun.replace(k.text) { _ in " " }) }
            else if skip.contains(k.name) { continue }
            else if isBlock(k) { b += " " + blocks([k], skip, 0).joined(separator: " ") + " " }
            else { b += inline(k, skip) }
        }
        return reMulti.replace(b) { _ in " " }
    }

    private static func wrap(_ mark: String, _ inner: String) -> String {
        let t = KA.trim(inner)
        if t.isEmpty { return inner }
        let lead = inner.utf16.first == 32 ? " " : ""
        let tail = inner.utf16.last == 32 ? " " : ""
        return lead + mark + t + mark + tail
    }

    private static func inline(_ n: XNode, _ skip: Set<String>) -> String {
        switch n.name {
        case "br": return "\n"
        case "b", "strong": return wrap("**", inlineAll(n.kids, skip))
        case "i", "em", "cite": return wrap("*", inlineAll(n.kids, skip))
        case "s", "strike", "del": return wrap("~~", inlineAll(n.kids, skip))
        case "mark": return wrap("==", inlineAll(n.kids, skip))
        case "code", "tt":
            let t = rawText(n)
            if t.isEmpty { return "" }
            return t.utf16.contains(96) ? "`` " + t + " ``" : "`" + t + "`"
        case "a":
            let href = KA.trim(n.attr("href"))
            let inner = inlineAll(n.kids, skip)
            let t = KA.trim(inner)
            if href.isEmpty || IX.starts(href, "#") || IX.starts(KU.lower(href), "javascript:") { return inner }
            if t.isEmpty { return "<" + href + ">" }
            return "[" + t + "](" + KU.lit(KU.lit(href, " ", "%20"), ")", "%29") + ")"
        case "img":
            let src = KA.trim(n.attr("src"))
            if src.isEmpty || IX.starts(src, "data:") { return "" }
            return "![" + KU.lit(KU.lit(n.attr("alt"), "[", ""), "]", "") + "](" + KU.lit(src, " ", "%20") + ")"
        case "en-todo": return n.attr("checked") == "true" ? "- [x] " : "- [ ] "
        case "en-media", "input": return ""
        default: return inlineAll(n.kids, skip)
        }
    }
}
