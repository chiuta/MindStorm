import Foundation

// Portul Swift al Views.kt (4/4): vederi salvate, raport → Markdown, instantanee în note.
// Pozițiile din text (`at`) sunt în caractere, ca în restul bazei Swift.

extension Views {
    // ------------------------------------------------------------------ vederi salvate

    static let DIR = "Views/"
    private static let saveKeys = ["scope", "filter", "cols", "sort", "group", "limit", "summary", "order", "date", "end", "month", "value", "op", "kind", "rows", "columns", "query"]

    static func path(_ name: String) -> String { DIR + Names.file(name) + ".md" }

    /// Textul notei unei vederi salvate: tipul în proprietăți, alegerile într-un bloc ` ```view `.
    static func defNote(_ type: String, _ m: [String: String], _ name: String) -> String {
        var sb = "---\nmindstorm-view: " + type + "\n---\n\n# " + name + "\n\n```view\n"
        for k in saveKeys {
            let x = a(m, k)
            if !x.isEmpty && k != "month" { sb += k + ": " + KU.lit(x, "\n", " ") + "\n" }
        }
        sb += "```\n"
        return sb
    }

    static func names(_ v: Vault) -> [String] {
        let l = v.paths.filter { p in TaskKit.starts(p, DIR) && (v.text(p).map { Md.frontmatter($0).0["mindstorm-view"] != nil } ?? false) }
        return KA.sorted(l.map { Md.baseName($0) }) { KA.cmp($0, $1) }
    }

    /// (tip, alegeri) ale unei vederi salvate.
    static func read(_ v: Vault, _ name: String) -> (String, [String: String])? {
        guard let p = v.paths.first(where: { TaskKit.starts($0, DIR) && TaskKit.eqIC(Md.baseName($0), name) }) else { return nil }
        guard let t = v.text(p), let pv = Md.frontmatter(t).0["mindstorm-view"] else { return nil }
        var m: [String: String] = [:]
        var inside = false
        for l in TaskKit.nl(t) {
            if KA.trim(l) == "```view" { inside = true; continue }
            if inside && KA.trim(l) == "```" { break }
            if inside {
                let i = Formula.indexOf16(l, ": ")
                if i > 0 { m[KA.trim(TaskKit.sub(l, 0, i))] = KA.trim(TaskKit.sub(l, i + 2)) }
            }
        }
        return (KA.kstr(pv), m)
    }

    // ------------------------------------------------------------------ raport -> Markdown

    static func linkTo(_ v: Vault, _ p: String) -> String {
        let b = Md.baseName(p)
        return v.paths.filter { TaskKit.eq(Md.baseName($0), b) }.count > 1 ? p.removingSuffix(".md") : b
    }

    private static func esc(_ s: String) -> String { KU.lit(KU.lit(s, "|", "\\|"), "\n", " ") }

    static func markdown(_ v: Vault, _ r: VReport, _ tr: (String) -> String) -> String {
        var sb = ""
        func item(_ i: RItem) -> String {
            let t = tr(i.text)
            let s = tr(i.sub)
            let name = i.path.map { "[[" + linkTo(v, $0) + "]]" } ?? t
            return name + (s.isEmpty ? "" : " — " + KU.lit(s, "\n", " · "))
        }
        for b in r.blocks {
            switch b {
            case .h(let t):
                sb += "**" + tr(t) + "**\n\n"
            case .l(let items):
                for i in items { sb += "- " + item(i) + "\n" }
                sb += "\n"
            case .t(let cols, let rows, let paths):
                sb += "| " + cols.map { esc(tr($0)) }.joined(separator: " | ") + " |\n"
                sb += "|" + cols.map { _ in "---" }.joined(separator: "|") + "|\n"
                for (i, row) in rows.enumerated() {
                    let p: String? = i < paths.count ? paths[i] : nil
                    let cells = row.enumerated().map { (j, x) -> String in j == 0 && p != nil ? "[[" + linkTo(v, p!) + "]]" : esc(x) }
                    sb += "| " + cells.joined(separator: " | ") + " |\n"
                }
                sb += "\n"
            case .board(let cols):
                for (n, items) in cols {
                    sb += "**" + tr(n) + "**\n"
                    for i in items { sb += "- " + item(i) + "\n" }
                    sb += "\n"
                }
            case .mono(let t):
                sb += "```\n" + t + "\n```\n\n"
            case .grid, .diff:
                break
            }
        }
        return KA.trimEnd(sb) + "\n"
    }

    // ------------------------------------------------------------------ instantanee în note

    private static func startMark(_ name: String) -> String { "%% view:" + name + ":start %%" }
    private static func endMark(_ name: String) -> String { "%% view:" + name + ":end %%" }

    static func snapshotBlock(_ c: Ctx, _ name: String) throws -> String? {
        guard let (type, m) = read(c.vault, name) else { return nil }
        let out = try run(type, c, m, Act(cmd: "view_run", args: ["name": name]))
        guard case .show(let r) = out else { return nil }
        return startMark(name) + "\n" + KA.trimEnd(markdown(c.vault, r, c.tr)) + "\n" + endMark(name)
    }

    /// Pune blocul instantaneu al vederii în text: înlocuiește blocul existent cu același nume sau îl inserează la `at`.
    static func place(_ text: String, _ name: String, _ block: String, _ at: Int) -> String {
        let t = Array(text)
        let end = Array(endMark(name))
        let s = KU.indexOf(t, Array(startMark(name)))
        let e = KU.indexOf(t, end)
        if s >= 0 && e > s { return String(t[0..<s]) + block + String(t[(e + end.count)...]) }
        let i = min(max(at, 0), t.count)
        return String(t[0..<i]) + block + "\n" + String(t[i...])
    }

    private static let markRe = TaskKit.Rx("%% view:(" + TaskKit.DOT + "+?):start %%")

    static func snapshotNames(_ text: String) -> [String] {
        var seen = Set<TaskKit.K16>()
        var out: [String] = []
        for h in markRe.findAll(text) where seen.insert(TaskKit.K16(h.g[1])).inserted { out.append(h.g[1]) }
        return out
    }

    /// Reface toate blocurile instantanee dintr-un text; returnează textul nou.
    static func refresh(_ c: Ctx, _ text: String) throws -> String {
        var t = text
        for n in snapshotNames(text) {
            if let b = try snapshotBlock(c, n) { t = place(t, n, b, 0) }
        }
        return t
    }
}
